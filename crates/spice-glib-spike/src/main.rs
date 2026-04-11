// Phase 4 spike — drive spice-client-glib-2.0 from Rust without spice-client-gtk.
//
// Goal: prove that we can construct a SpiceSession, configure host/port/password
// via GObject properties, connect, receive a `channel-new` callback for the
// display channel, and read framebuffer dimensions on `display-primary-create`.
//
// If this works, the Qt6 viewer rewrite is feasible: the only piece left is
// blitting the framebuffer pointer (which is just a guint8*) into a QImage and
// painting it from a QQuickItem / QWidget — well-trodden Qt territory.
//
// Usage:
//   spice-glib-spike <host> <port> [password]
//
// Run against a real running VM whose <graphics type='spice'> is bound to a
// known host:port. The spike runs the GLib main loop for ~10 seconds, prints
// every channel and the first framebuffer it sees, then exits.

use std::env;
use std::ffi::{c_char, c_int, c_uint, c_void, CStr, CString};
use std::os::raw::c_long;
use std::process::ExitCode;
use std::ptr;
use std::time::{Duration, Instant};

// ---------- Opaque GLib / GObject / SPICE types ----------

#[repr(C)] struct GMainLoop  { _p: [u8; 0] }
#[repr(C)] struct GMainContext { _p: [u8; 0] }
#[repr(C)] struct GObject    { _p: [u8; 0] }
#[repr(C)] struct GError     { _p: [u8; 0] }

type GType    = usize;
type Gboolean = c_int;
type Guint    = c_uint;
type Gpointer = *mut c_void;
type GCallback = Option<unsafe extern "C" fn()>;

#[repr(C)]
#[derive(Default)]
struct GValue {
    g_type: GType,
    data: [u64; 2],
}

// ---------- GLib bindings (variadic-free subset) ----------

#[link(name = "glib-2.0")]
unsafe extern "C" {
    fn g_main_loop_new(ctx: *mut GMainContext, is_running: Gboolean) -> *mut GMainLoop;
    fn g_main_loop_run(loop_: *mut GMainLoop);
    fn g_main_loop_quit(loop_: *mut GMainLoop);
    fn g_main_loop_unref(loop_: *mut GMainLoop);

    fn g_timeout_add_seconds(
        interval: Guint,
        function: unsafe extern "C" fn(Gpointer) -> Gboolean,
        data: Gpointer,
    ) -> Guint;
}

#[link(name = "gobject-2.0")]
unsafe extern "C" {
    fn g_value_init(value: *mut GValue, g_type: GType) -> *mut GValue;
    fn g_value_unset(value: *mut GValue);
    fn g_value_set_string(value: *mut GValue, v_string: *const c_char);
    fn g_value_set_uint(value: *mut GValue, v_uint: c_uint);

    fn g_object_set_property(object: *mut GObject, property_name: *const c_char, value: *const GValue);
    fn g_object_get_property(object: *mut GObject, property_name: *const c_char, value: *mut GValue);
    fn g_object_unref(object: Gpointer);

    fn g_signal_connect_data(
        instance: Gpointer,
        detailed_signal: *const c_char,
        c_handler: GCallback,
        data: Gpointer,
        destroy_data: Gpointer,
        connect_flags: c_int,
    ) -> c_long;

    fn g_type_check_instance_is_a(instance: Gpointer, iface_type: GType) -> Gboolean;
}

// gtype well-known constants — these are macros expanded from gtype.h.
// On every glibc/glib-2 platform, the basic GTypes are stable small ints:
//   G_TYPE_STRING  = ((16) << 2)  = 64
//   G_TYPE_UINT    = ((7)  << 2)  = 28
const G_TYPE_STRING: GType = 16 << 2;
const G_TYPE_UINT:   GType = 7  << 2;

// ---------- SPICE bindings ----------

#[link(name = "spice-client-glib-2.0")]
unsafe extern "C" {
    fn spice_session_new() -> *mut GObject;
    fn spice_session_connect(session: *mut GObject) -> Gboolean;
    fn spice_session_disconnect(session: *mut GObject);

    fn spice_channel_get_type() -> GType;
    fn spice_channel_connect(channel: *mut GObject) -> Gboolean;
    fn spice_display_channel_get_type() -> GType;
    fn spice_main_channel_get_type() -> GType;

    fn spice_display_channel_get_primary(
        channel: *mut GObject,
        surface_id: u32,
        primary: *mut SpiceDisplayPrimary,
    ) -> Gboolean;

    fn spice_main_channel_update_display_enabled(
        channel: *mut GObject,
        id: c_int,
        enabled: Gboolean,
        update: Gboolean,
    );
    fn spice_main_channel_update_display(
        channel: *mut GObject,
        id: c_int,
        x: c_int,
        y: c_int,
        width: c_int,
        height: c_int,
        update: Gboolean,
    );
}

#[repr(C)]
struct SpiceDisplayPrimary {
    format: c_int,
    width:  c_int,
    height: c_int,
    stride: c_int,
    shmid:  c_int,
    data:   *mut u8,
    marked: Gboolean,
}

// ---------- Helpers for setting object properties ----------

unsafe fn set_string_property(obj: *mut GObject, name: &str, value: &str) {
    let cname = CString::new(name).unwrap();
    let cval = CString::new(value).unwrap();
    let mut gv = GValue::default();
    unsafe {
        g_value_init(&mut gv, G_TYPE_STRING);
        g_value_set_string(&mut gv, cval.as_ptr());
        g_object_set_property(obj, cname.as_ptr(), &gv);
        g_value_unset(&mut gv);
    }
}

unsafe fn set_uint_property(obj: *mut GObject, name: &str, value: u32) {
    let cname = CString::new(name).unwrap();
    let mut gv = GValue::default();
    unsafe {
        g_value_init(&mut gv, G_TYPE_UINT);
        g_value_set_uint(&mut gv, value);
        g_object_set_property(obj, cname.as_ptr(), &gv);
        g_value_unset(&mut gv);
    }
}

// ---------- Shared state passed to GLib callbacks ----------

struct SpikeState {
    main_loop: *mut GMainLoop,
    saw_display_channel: bool,
    saw_primary: bool,
    main_channel: *mut GObject,
}

// ---------- Signal handlers ----------

unsafe extern "C" fn on_display_primary_create(
    _channel: *mut GObject,
    format: c_int,
    width:  c_int,
    height: c_int,
    stride: c_int,
    shmid:  c_int,
    data:   *mut c_void,
    user_data: Gpointer,
) {
    let state = unsafe { &mut *(user_data as *mut SpikeState) };
    println!(
        "[spike] display-primary-create  format={format}  {width}x{height}  stride={stride}  shmid={shmid}  data={data:?}"
    );
    state.saw_primary = true;
    // Quit shortly after the first frame so the spike exits cleanly.
    unsafe { g_main_loop_quit(state.main_loop) };
}

unsafe extern "C" fn on_display_invalidate(
    _channel: *mut GObject,
    x: c_int,
    y: c_int,
    w: c_int,
    h: c_int,
    _user_data: Gpointer,
) {
    println!("[spike] display-invalidate    x={x} y={y} w={w} h={h}");
}

unsafe extern "C" fn on_main_channel_event(
    channel: *mut GObject,
    event: c_int,
    _user_data: Gpointer,
) {
    println!("[spike] main channel-event    event={event}");
    // SPICE_CHANNEL_OPENED == 10. Now that the main channel is fully up,
    // tell the server we want display 0 enabled at a default resolution so
    // qemu's SPICE backend pushes the primary surface.
    if event == 10 {
        unsafe {
            spice_main_channel_update_display(channel, 0, 0, 0, 1024, 768, 1);
            spice_main_channel_update_display_enabled(channel, 0, 1, 1);
        }
        println!("[spike] requested display 0 enabled @ 1024x768");
    }
}

unsafe extern "C" fn on_channel_new(
    _session: *mut GObject,
    channel: *mut GObject,
    user_data: Gpointer,
) {
    let state = unsafe { &mut *(user_data as *mut SpikeState) };

    let display_t = unsafe { spice_display_channel_get_type() };
    let main_t    = unsafe { spice_main_channel_get_type() };

    if unsafe { g_type_check_instance_is_a(channel as Gpointer, display_t) } != 0 {
        println!("[spike] channel-new          DISPLAY");
        state.saw_display_channel = true;
        // spice-gtk's SpiceDisplay calls this in its channel-new handler
        // so the display channel actually negotiates with the server.
        let connected = unsafe { spice_channel_connect(channel) };
        println!("[spike] spice_channel_connect(DISPLAY) = {connected}");

        let sig_create = CString::new("display-primary-create").unwrap();
        let sig_inval  = CString::new("display-invalidate").unwrap();
        unsafe {
            g_signal_connect_data(
                channel as Gpointer,
                sig_create.as_ptr(),
                Some(std::mem::transmute::<
                    unsafe extern "C" fn(*mut GObject, c_int, c_int, c_int, c_int, c_int, *mut c_void, Gpointer),
                    unsafe extern "C" fn(),
                >(on_display_primary_create)),
                user_data,
                ptr::null_mut(),
                0,
            );
            g_signal_connect_data(
                channel as Gpointer,
                sig_inval.as_ptr(),
                Some(std::mem::transmute::<
                    unsafe extern "C" fn(*mut GObject, c_int, c_int, c_int, c_int, Gpointer),
                    unsafe extern "C" fn(),
                >(on_display_invalidate)),
                user_data,
                ptr::null_mut(),
                0,
            );
        }
    } else if unsafe { g_type_check_instance_is_a(channel as Gpointer, main_t) } != 0 {
        println!("[spike] channel-new          MAIN");
        state.main_channel = channel;
        let sig = CString::new("channel-event").unwrap();
        unsafe {
            g_signal_connect_data(
                channel as Gpointer,
                sig.as_ptr(),
                Some(std::mem::transmute::<
                    unsafe extern "C" fn(*mut GObject, c_int, Gpointer),
                    unsafe extern "C" fn(),
                >(on_main_channel_event)),
                user_data,
                ptr::null_mut(),
                0,
            );
        }
    } else {
        println!("[spike] channel-new          (other type)");
    }
}

unsafe extern "C" fn on_timeout(user_data: Gpointer) -> Gboolean {
    let state = unsafe { &mut *(user_data as *mut SpikeState) };
    eprintln!(
        "[spike] timeout — display_channel_seen={}  primary_seen={}",
        state.saw_display_channel, state.saw_primary
    );
    unsafe { g_main_loop_quit(state.main_loop) };
    0 // remove the source
}

// ---------- main ----------

fn main() -> ExitCode {
    let args: Vec<String> = env::args().collect();
    if args.len() < 3 {
        eprintln!("usage: {} <host> <port> [password]", args[0]);
        return ExitCode::from(2);
    }
    let host = args[1].as_str();
    let port: u32 = args[2].parse().expect("port must be a number");
    let password = args.get(3).map(|s| s.as_str());

    println!("[spike] connecting to spice://{host}:{port}");

    unsafe {
        let session = spice_session_new();
        assert!(!session.is_null(), "spice_session_new returned NULL");

        set_string_property(session, "host", host);
        set_uint_property(session, "port", port);
        if let Some(pw) = password {
            set_string_property(session, "password", pw);
        }

        let main_loop = g_main_loop_new(ptr::null_mut(), 0);
        let mut state = Box::new(SpikeState {
            main_loop,
            saw_display_channel: false,
            saw_primary: false,
            main_channel: ptr::null_mut(),
        });
        let state_ptr: *mut SpikeState = &mut *state;

        let sig_chan = CString::new("channel-new").unwrap();
        g_signal_connect_data(
            session as Gpointer,
            sig_chan.as_ptr(),
            Some(std::mem::transmute::<
                unsafe extern "C" fn(*mut GObject, *mut GObject, Gpointer),
                unsafe extern "C" fn(),
            >(on_channel_new)),
            state_ptr as Gpointer,
            ptr::null_mut(),
            0,
        );

        if spice_session_connect(session) == 0 {
            eprintln!("[spike] spice_session_connect returned FALSE");
            return ExitCode::from(1);
        }

        // Hard 10-second cap so we don't hang on a misconfigured endpoint.
        g_timeout_add_seconds(10, on_timeout, state_ptr as Gpointer);

        let started = Instant::now();
        g_main_loop_run(main_loop);
        println!("[spike] main loop exited after {:?}", started.elapsed());

        spice_session_disconnect(session);
        g_object_unref(session as Gpointer);
        g_main_loop_unref(main_loop);

        if state.saw_primary {
            println!("[spike] OK — saw primary framebuffer");
            ExitCode::from(0)
        } else if state.saw_display_channel {
            println!("[spike] PARTIAL — display channel opened but no primary frame yet");
            ExitCode::from(0)
        } else {
            println!("[spike] FAILED — never saw display channel");
            ExitCode::from(1)
        }
    }
}
