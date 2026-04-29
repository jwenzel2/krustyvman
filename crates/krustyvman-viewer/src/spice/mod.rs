// SPICE client FFI — raw bindings to spice-client-glib-2.0.
//
// Runs SpiceSession on Qt's main thread, relying on Qt's QEventDispatcherGlib
// to iterate the default GMainContext (which is how spice-gtk is designed to
// be driven). An earlier version ran SPICE on a dedicated thread with its own
// thread-default GMainContext; the tick diagnostic showed that main loop did
// iterate but spice-gtk's `g_task_run_in_thread`-based coroutine dispatch
// never fired, so the main channel never connected. Single-threaded on Qt's
// default context avoids that entire class of problem.
//
// When the display channel delivers framebuffer data, we call the C++
// display_item_post_frame() function to push pixels directly to the Qt
// DisplayItem (thread-safe via QueuedConnection signal).
//
// No GTK dependency — only glib-2.0 + gobject-2.0 + spice-client-glib-2.0.

pub mod sys;

use std::ffi::{CStr, CString};
use std::ptr;
use std::sync::atomic::{AtomicPtr, Ordering};
use std::sync::Arc;

use sys::*;

// C++ function defined in DisplayItem.cpp — posts frame data to the
// Qt DisplayItem singleton (thread-safe via QueuedConnection).
extern "C" {
    fn display_item_post_frame(data: *const u8, width: i32, height: i32, stride: i32);
}

// C++ clipboard bridge (see cpp/ClipboardBridge.h).
extern "C" {
    fn clipboard_bridge_init();
    fn clipboard_bridge_set_callback(
        cb: Option<unsafe extern "C" fn(*const std::os::raw::c_char, *mut std::ffi::c_void)>,
        user_data: *mut std::ffi::c_void,
    );
    fn clipboard_bridge_set_enabled(enabled: i32);
    fn clipboard_bridge_set_host_text(utf8: *const std::os::raw::c_char);
    fn clipboard_bridge_get_host_text() -> *mut std::os::raw::c_char;
    fn clipboard_bridge_free(s: *mut std::os::raw::c_char);
}

// Global pointer to the currently-active SessionState so the C++ clipboard
// bridge callback can reach it. Updated on connect/disconnect (on the Qt
// main thread). Null when no SPICE session is active.
static CURRENT_SESSION: AtomicPtr<SessionState> = AtomicPtr::new(ptr::null_mut());

/// Callback for input channel readiness.
pub type InputReadyCallback = Arc<dyn Fn(bool) + Send + Sync>;

/// Callback for channel-closed / disconnection events.
pub type DisconnectCallback = Arc<dyn Fn() + Send + Sync>;

/// Callback fired when the guest's spice-vdagent connect / disconnects.
/// The boolean reflects the `agent-connected` property on the main channel.
pub type AgentStateCallback = Arc<dyn Fn(bool) + Send + Sync>;

/// Shared state passed to GLib signal handlers. Everything in this struct is
/// accessed only from the Qt main thread (where SPICE runs), so no locking.
struct SessionState {
    session: *mut GObject,
    on_input_ready: InputReadyCallback,
    on_disconnect: DisconnectCallback,
    on_agent_state: AgentStateCallback,
    inputs_channel: Option<*mut GObject>,
    main_channel: Option<*mut GObject>,
    usb_manager: Option<*mut GObject>,
    inputs_ready: bool,
    agent_connected: bool,
    /// User-toggled clipboard sharing. When false, all clipboard signal
    /// handlers early-return and host clipboard changes are ignored.
    clipboard_enabled: bool,
    primary_width: i32,
    primary_height: i32,
    primary_stride: i32,
    primary_data: *mut u8,
    // Leading+trailing invalidate coalescing. SPICE fires many
    // display-invalidate signals per visible frame (one per dirty
    // rect); we post the full framebuffer on the first one and then
    // debounce subsequent invalidates into a single post via a ~16ms
    // (60Hz) timer. Without this, a busy guest UI (video, scrolling)
    // triggers a full `QImage::copy()` per rect — the dominant CPU
    // cost in the console.
    frame_dirty: bool,
    frame_scheduled: bool,
}

/// Description of a USB device exposed by the SPICE usb manager.
#[derive(Clone)]
pub struct UsbDeviceInfo {
    pub description: String,
    pub connected: bool,
}

/// Handle to a running SPICE session. Dropping it disconnects.
/// Lives on the Qt main thread — the raw pointers inside are only valid
/// there, so SpiceHandle is intentionally !Send + !Sync.
pub struct SpiceHandle {
    state: *mut SessionState,
    usb_devices: Vec<*mut std::ffi::c_void>,
}

impl Drop for SpiceHandle {
    fn drop(&mut self) {
        if self.state.is_null() {
            return;
        }
        unsafe {
            // Clear the global session pointer before freeing the state so
            // the clipboard bridge callback doesn't dereference a freed box.
            let _ = CURRENT_SESSION.compare_exchange(
                self.state,
                ptr::null_mut(),
                Ordering::SeqCst,
                Ordering::SeqCst,
            );
            clipboard_bridge_set_enabled(0);
            let state = Box::from_raw(self.state);
            spice_session_disconnect(state.session);
            g_object_unref(state.session as Gpointer);
        }
        self.state = ptr::null_mut();
    }
}

impl SpiceHandle {
    fn state(&self) -> Option<&SessionState> {
        if self.state.is_null() {
            None
        } else {
            Some(unsafe { &*self.state })
        }
    }

    fn state_mut(&mut self) -> Option<&mut SessionState> {
        if self.state.is_null() {
            None
        } else {
            Some(unsafe { &mut *self.state })
        }
    }

    pub fn send_key(&self, scancode: u32, press: bool) {
        let Some(state) = self.state() else { return };
        if !state.inputs_ready {
            return;
        }
        let Some(inputs) = state.inputs_channel else { return };
        unsafe {
            if press {
                spice_inputs_key_press(inputs, scancode);
            } else {
                spice_inputs_key_release(inputs, scancode);
            }
        }
    }

    pub fn send_mouse_motion(&self, x: i32, y: i32, button_mask: i32) {
        let Some(state) = self.state() else { return };
        if !state.inputs_ready {
            return;
        }
        let Some(inputs) = state.inputs_channel else { return };
        unsafe {
            spice_inputs_position(inputs, x, y, 0, button_mask);
        }
    }

    pub fn send_mouse_button(&self, button: i32, press: bool) {
        let Some(state) = self.state() else { return };
        if !state.inputs_ready {
            return;
        }
        let Some(inputs) = state.inputs_channel else { return };
        unsafe {
            if press {
                spice_inputs_button_press(inputs, button, 0);
            } else {
                spice_inputs_button_release(inputs, button, 0);
            }
        }
    }

    /// Tell the guest to reconfigure its primary display to `width x height`.
    /// This only has effect when `spice-vdagent` is running inside the guest;
    /// otherwise the monitor-config message is silently dropped. Callers
    /// should gate the user action on the `on_agent_state` callback.
    pub fn update_guest_resolution(&self, width: i32, height: i32) {
        let Some(state) = self.state() else { return };
        let Some(main) = state.main_channel else { return };
        unsafe {
            spice_main_channel_update_display(main, 0, 0, 0, width, height, 1);
            spice_main_channel_send_monitor_config(main);
        }
    }

    /// Fetch the USB device manager lazily, caching it on SessionState.
    unsafe fn usb_manager(state: &mut SessionState) -> *mut GObject {
        if let Some(mgr) = state.usb_manager {
            return mgr;
        }
        let mut err: *mut GError = ptr::null_mut();
        let mgr = spice_usb_device_manager_get(state.session, &mut err);
        if !err.is_null() {
            let cstr = CStr::from_ptr((*err).message);
            log::warn!("spice_usb_device_manager_get: {}", cstr.to_string_lossy());
            g_error_free(err);
        }
        state.usb_manager = if mgr.is_null() { None } else { Some(mgr) };
        mgr
    }

    /// Snapshot the current USB device list. Populates the internal slot
    /// vector used by connect/disconnect at the same indices.
    pub fn list_usb_devices(&mut self) -> Vec<UsbDeviceInfo> {
        let Some(state) = self.state_mut() else { return Vec::new() };
        let mgr = unsafe { Self::usb_manager(state) };
        if mgr.is_null() {
            return Vec::new();
        }
        let arr = unsafe { spice_usb_device_manager_get_devices(mgr) };
        if arr.is_null() {
            return Vec::new();
        }
        let len = unsafe { (*arr).len } as usize;
        let mut infos = Vec::with_capacity(len);
        let mut slots = Vec::with_capacity(len);
        let fmt = CString::new("%s %s %s at %d-%d").unwrap();
        for i in 0..len {
            let dev = unsafe { *(*arr).pdata.add(i) };
            if dev.is_null() {
                continue;
            }
            let desc = unsafe {
                let desc_c = spice_usb_device_get_description(dev, fmt.as_ptr());
                if desc_c.is_null() {
                    format!("USB device {i}")
                } else {
                    let s = CStr::from_ptr(desc_c).to_string_lossy().into_owned();
                    g_free(desc_c as Gpointer);
                    s
                }
            };
            let connected =
                unsafe { spice_usb_device_manager_is_device_connected(mgr, dev) != 0 };
            infos.push(UsbDeviceInfo { description: desc, connected });
            slots.push(dev);
        }
        self.usb_devices = slots;
        infos
    }

    pub fn connect_usb_device(&mut self, index: usize) {
        let Some(&dev) = self.usb_devices.get(index) else { return };
        let Some(state) = self.state_mut() else { return };
        unsafe {
            let mgr = Self::usb_manager(state);
            if mgr.is_null() {
                return;
            }
            spice_usb_device_manager_connect_device_async(
                mgr,
                dev,
                ptr::null_mut(),
                None,
                ptr::null_mut(),
            );
        }
    }

    pub fn disconnect_usb_device(&mut self, index: usize) {
        let Some(&dev) = self.usb_devices.get(index) else { return };
        let Some(state) = self.state_mut() else { return };
        unsafe {
            let mgr = Self::usb_manager(state);
            if mgr.is_null() {
                return;
            }
            spice_usb_device_manager_disconnect_device(mgr, dev);
        }
    }

    /// Toggle clipboard sharing between host and guest. Silently no-ops
    /// until the guest's spice-vdagent has connected; callers should gate
    /// the user action on `agent_connected`.
    ///
    /// When enabled and a main channel exists, this also grabs the current
    /// host selection (if any) so the guest immediately sees it.
    pub fn set_clipboard_enabled(&mut self, enabled: bool) {
        let Some(state) = self.state_mut() else { return };
        state.clipboard_enabled = enabled;
        unsafe {
            clipboard_bridge_set_enabled(if enabled { 1 } else { 0 });
        }
        if !enabled {
            if let Some(main) = state.main_channel {
                unsafe {
                    spice_main_clipboard_selection_release(
                        main,
                        VD_AGENT_CLIPBOARD_SELECTION_CLIPBOARD,
                    );
                }
            }
            return;
        }
        // Grab current host text (if any) so the guest can paste
        // immediately without waiting for the next host copy.
        if let Some(main) = state.main_channel {
            unsafe {
                let text_ptr = clipboard_bridge_get_host_text();
                if !text_ptr.is_null() {
                    let types = [VD_AGENT_CLIPBOARD_UTF8_TEXT];
                    spice_main_clipboard_selection_grab(
                        main,
                        VD_AGENT_CLIPBOARD_SELECTION_CLIPBOARD,
                        types.as_ptr(),
                        types.len() as u32,
                    );
                    clipboard_bridge_free(text_ptr);
                }
            }
        }
    }
}

/// Connect to a SPICE server. Runs on the caller's (Qt main) thread using
/// the default GMainContext, which Qt's event dispatcher iterates.
pub fn connect(
    host: &str,
    port: u32,
    password: &str,
    on_input_ready: InputReadyCallback,
    on_disconnect: DisconnectCallback,
    on_agent_state: AgentStateCallback,
) -> SpiceHandle {
    unsafe {
        let session = spice_session_new();
        assert!(!session.is_null());

        set_string_property(session, "host", host);
        // SpiceSession's "port" property is a string ("5900"), not a uint.
        set_string_property(session, "port", &port.to_string());
        // Always set the password property — even to empty — so spice-gtk's
        // send_spice_ticket path encrypts and sends an empty ticket. If the
        // property is left unset, c->password remains NULL and the coroutine
        // stalls after "use mini header" without sending the auth reply.
        set_string_property(session, "password", password);
        log::info!("SPICE session configured for {host}:{port} (password_len={})", password.len());

        let state = Box::into_raw(Box::new(SessionState {
            session,
            on_input_ready,
            on_disconnect,
            on_agent_state,
            inputs_channel: None,
            main_channel: None,
            usb_manager: None,
            inputs_ready: false,
            agent_connected: false,
            clipboard_enabled: false,
            primary_width: 0,
            primary_height: 0,
            primary_stride: 0,
            primary_data: ptr::null_mut(),
            frame_dirty: false,
            frame_scheduled: false,
        }));

        // Publish the current session for the clipboard bridge callback.
        CURRENT_SESSION.store(state, Ordering::SeqCst);
        clipboard_bridge_init();
        clipboard_bridge_set_callback(Some(on_host_clipboard_changed), ptr::null_mut());

        let sig = CString::new("channel-new").unwrap();
        g_signal_connect_data(
            session as Gpointer,
            sig.as_ptr(),
            Some(std::mem::transmute::<
                unsafe extern "C" fn(*mut GObject, *mut GObject, Gpointer),
                unsafe extern "C" fn(),
            >(on_channel_new)),
            state as Gpointer,
            ptr::null_mut(),
            0,
        );

        // Diagnostic: attach a 1-second tick to the DEFAULT context (the one
        // Qt's QEventDispatcherGlib iterates). If ticks fire, Qt is iterating
        // and any GLib sources attached to default will run; if they don't
        // fire, the event loop isn't dispatching GLib sources after QML load.
        unsafe extern "C" fn tick_cb(_user_data: Gpointer) -> Gboolean {
            log::info!("Qt main tick (default context iterating)");
            1 // G_SOURCE_CONTINUE
        }
        g_timeout_add_seconds(1, tick_cb, ptr::null_mut());

        // Safety-net poller: every 2 seconds, re-read `agent-connected`
        // from the main channel. Some spice-gtk builds don't emit the
        // notify or main-agent-update signals reliably on initial
        // connect (reported in-wild); this loop closes the gap.
        unsafe extern "C" fn agent_poll_cb(_user_data: Gpointer) -> Gboolean {
            let state_ptr = CURRENT_SESSION.load(Ordering::SeqCst);
            if state_ptr.is_null() {
                return 0; // G_SOURCE_REMOVE — session gone
            }
            let state = &mut *state_ptr;
            let Some(main) = state.main_channel else {
                return 1; // keep polling until main channel is up
            };
            let connected = read_agent_connected(main);
            if connected != state.agent_connected {
                log::info!("SPICE: agent poll detected change -> {connected}");
                state.agent_connected = connected;
                (state.on_agent_state)(connected);
            }
            1 // G_SOURCE_CONTINUE
        }
        g_timeout_add_seconds(2, agent_poll_cb, ptr::null_mut());

        let connect_ok = spice_session_connect(session);
        log::info!("spice_session_connect -> {connect_ok}");
        if connect_ok == 0 {
            log::error!("spice_session_connect returned FALSE");
            CURRENT_SESSION.store(ptr::null_mut(), Ordering::SeqCst);
            let state = Box::from_raw(state);
            g_object_unref(state.session as Gpointer);
            return SpiceHandle { state: ptr::null_mut(), usb_devices: Vec::new() };
        }

        SpiceHandle { state, usb_devices: Vec::new() }
    }
}

// ---------- GLib signal handlers ----------

unsafe extern "C" fn on_channel_new(
    _session: *mut GObject,
    channel: *mut GObject,
    user_data: Gpointer,
) {
    let state = &mut *(user_data as *mut SessionState);

    let display_t = spice_display_channel_get_type();
    let main_t = spice_main_channel_get_type();
    let inputs_t = spice_inputs_channel_get_type();

    if g_type_check_instance_is_a(channel as Gpointer, display_t) != 0 {
        log::info!("SPICE: display channel");
        spice_channel_connect(channel);

        let sig_create = CString::new("display-primary-create").unwrap();
        let sig_inval = CString::new("display-invalidate").unwrap();
        g_signal_connect_data(
            channel as Gpointer,
            sig_create.as_ptr(),
            Some(std::mem::transmute::<
                unsafe extern "C" fn(*mut GObject, i32, i32, i32, i32, i32, *mut std::ffi::c_void, Gpointer),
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
                unsafe extern "C" fn(*mut GObject, i32, i32, i32, i32, Gpointer),
                unsafe extern "C" fn(),
            >(on_display_invalidate)),
            user_data,
            ptr::null_mut(),
            0,
        );
    } else if g_type_check_instance_is_a(channel as Gpointer, main_t) != 0 {
        log::info!("SPICE: main channel");
        state.main_channel = Some(channel);
        let sig = CString::new("channel-event").unwrap();
        g_signal_connect_data(
            channel as Gpointer,
            sig.as_ptr(),
            Some(std::mem::transmute::<
                unsafe extern "C" fn(*mut GObject, i32, Gpointer),
                unsafe extern "C" fn(),
            >(on_main_channel_event)),
            user_data,
            ptr::null_mut(),
            0,
        );
        // Track guest spice-vdagent state. We listen to two signals:
        //   * `main-agent-update` — fires on caps changes.
        //   * `notify::agent-connected` — fires on the GObject property
        //     change. More reliable than the former, which some spice-gtk
        //     versions only emit for capability updates, not for initial
        //     connect.
        // Then immediately read the current property value in case the
        // agent announced itself before we subscribed (a real race: on a
        // fast reboot the agent is up before the main channel finishes
        // opening on the viewer side).
        let agent_sig = CString::new("main-agent-update").unwrap();
        g_signal_connect_data(
            channel as Gpointer,
            agent_sig.as_ptr(),
            Some(std::mem::transmute::<
                unsafe extern "C" fn(*mut GObject, Gpointer),
                unsafe extern "C" fn(),
            >(on_main_agent_update)),
            user_data,
            ptr::null_mut(),
            0,
        );
        let notify_sig = CString::new("notify::agent-connected").unwrap();
        g_signal_connect_data(
            channel as Gpointer,
            notify_sig.as_ptr(),
            Some(std::mem::transmute::<
                unsafe extern "C" fn(*mut GObject, *mut std::ffi::c_void, Gpointer),
                unsafe extern "C" fn(),
            >(on_notify_agent_connected)),
            user_data,
            ptr::null_mut(),
            0,
        );
        // Initial read — fires the callback if already connected.
        let initial = read_agent_connected(channel);
        log::info!("SPICE: initial agent-connected read = {initial}");
        if initial != state.agent_connected {
            state.agent_connected = initial;
            (state.on_agent_state)(initial);
        }

        // Clipboard relay: four signals from the main channel cover the
        // VD-Agent clipboard protocol. All four are gated on
        // state.clipboard_enabled at dispatch time.
        let grab_sig = CString::new("main-clipboard-selection-grab").unwrap();
        g_signal_connect_data(
            channel as Gpointer,
            grab_sig.as_ptr(),
            Some(std::mem::transmute::<
                unsafe extern "C" fn(*mut GObject, u32, *const u32, u32, Gpointer),
                unsafe extern "C" fn(),
            >(on_clipboard_selection_grab)),
            user_data,
            ptr::null_mut(),
            0,
        );
        let req_sig = CString::new("main-clipboard-selection-request").unwrap();
        g_signal_connect_data(
            channel as Gpointer,
            req_sig.as_ptr(),
            Some(std::mem::transmute::<
                unsafe extern "C" fn(*mut GObject, u32, u32, Gpointer) -> Gboolean,
                unsafe extern "C" fn(),
            >(on_clipboard_selection_request)),
            user_data,
            ptr::null_mut(),
            0,
        );
        let data_sig = CString::new("main-clipboard-selection").unwrap();
        g_signal_connect_data(
            channel as Gpointer,
            data_sig.as_ptr(),
            Some(std::mem::transmute::<
                unsafe extern "C" fn(*mut GObject, u32, u32, *const u8, u32, Gpointer),
                unsafe extern "C" fn(),
            >(on_clipboard_selection_data)),
            user_data,
            ptr::null_mut(),
            0,
        );
        let rel_sig = CString::new("main-clipboard-selection-release").unwrap();
        g_signal_connect_data(
            channel as Gpointer,
            rel_sig.as_ptr(),
            Some(std::mem::transmute::<
                unsafe extern "C" fn(*mut GObject, u32, Gpointer),
                unsafe extern "C" fn(),
            >(on_clipboard_selection_release)),
            user_data,
            ptr::null_mut(),
            0,
        );
        // spice_session_connect is supposed to start the main channel
        // coroutine, but if init() fires during QML load (before the Qt
        // event loop is pumping GLib idle sources), the scheduled work never
        // runs. Call spice_channel_connect explicitly to force the coroutine
        // to start — it's idempotent if already queued.
        let ok = spice_channel_connect(channel);
        log::info!("SPICE: spice_channel_connect(main) -> {ok}");
    } else if g_type_check_instance_is_a(channel as Gpointer, inputs_t) != 0 {
        log::info!("SPICE: inputs channel");
        spice_channel_connect(channel);
        state.inputs_channel = Some(channel);
        let sig = CString::new("channel-event").unwrap();
        g_signal_connect_data(
            channel as Gpointer,
            sig.as_ptr(),
            Some(std::mem::transmute::<
                unsafe extern "C" fn(*mut GObject, i32, Gpointer),
                unsafe extern "C" fn(),
            >(on_inputs_channel_event)),
            user_data,
            ptr::null_mut(),
            0,
        );
    }
}

unsafe extern "C" fn on_main_channel_event(
    channel: *mut GObject,
    event: i32,
    user_data: Gpointer,
) {
    let state = &mut *(user_data as *mut SessionState);
    log::info!("SPICE: main channel-event {event}");
    // SPICE_CHANNEL_OPENED = 10: tell the server display 0 is enabled so
    // qemu's SPICE backend actually pushes the display channel. Without
    // this some servers open the main channel but never create display.
    if event == 10 {
        spice_main_channel_update_display_enabled(channel, 0, 1, 1);
        log::info!("SPICE: requested display 0 enabled");
        // Re-read agent state now that the channel is fully open.
        let connected = read_agent_connected(channel);
        log::info!("SPICE: post-opened agent-connected = {connected}");
        if connected != state.agent_connected {
            state.agent_connected = connected;
            (state.on_agent_state)(connected);
        }
    }
    // SPICE_CHANNEL_CLOSED = 12, SPICE_CHANNEL_ERROR_* >= 13
    if event >= 12 {
        log::info!("SPICE: channel closed/error (event={event})");
        if state.agent_connected {
            state.agent_connected = false;
            (state.on_agent_state)(false);
        }
        (state.on_disconnect)();
    }
}

unsafe fn read_agent_connected(channel: *mut GObject) -> bool {
    let name = CString::new("agent-connected").unwrap();
    let mut gv = GValue::default();
    g_value_init(&mut gv, G_TYPE_BOOLEAN);
    g_object_get_property(channel, name.as_ptr(), &mut gv);
    let connected = g_value_get_boolean(&gv) != 0;
    g_value_unset(&mut gv);
    connected
}

unsafe extern "C" fn on_main_agent_update(
    channel: *mut GObject,
    user_data: Gpointer,
) {
    let state = &mut *(user_data as *mut SessionState);
    let connected = read_agent_connected(channel);
    log::info!("SPICE: main-agent-update agent_connected={connected}");
    if connected != state.agent_connected {
        state.agent_connected = connected;
        (state.on_agent_state)(connected);
    }
}

unsafe extern "C" fn on_notify_agent_connected(
    channel: *mut GObject,
    _pspec: *mut std::ffi::c_void,
    user_data: Gpointer,
) {
    let state = &mut *(user_data as *mut SessionState);
    let connected = read_agent_connected(channel);
    log::info!("SPICE: notify::agent-connected = {connected}");
    if connected != state.agent_connected {
        state.agent_connected = connected;
        (state.on_agent_state)(connected);
    }
}

unsafe extern "C" fn on_inputs_channel_event(
    channel: *mut GObject,
    event: i32,
    user_data: Gpointer,
) {
    let state = &mut *(user_data as *mut SessionState);
    log::info!("SPICE: inputs channel-event {event}");

    // SPICE_CHANNEL_OPENED = 10
    if event == 10 {
        state.inputs_channel = Some(channel);
        state.inputs_ready = true;
        (state.on_input_ready)(true);
        return;
    }

    // SPICE_CHANNEL_CLOSED = 12, SPICE_CHANNEL_ERROR_* >= 13
    if event >= 12 {
        state.inputs_ready = false;
        state.inputs_channel = None;
        (state.on_input_ready)(false);
    }
}

unsafe extern "C" fn on_display_primary_create(
    _channel: *mut GObject,
    format: i32,
    width: i32,
    height: i32,
    stride: i32,
    _shmid: i32,
    data: *mut std::ffi::c_void,
    user_data: Gpointer,
) {
    let state = &mut *(user_data as *mut SessionState);
    log::info!(
        "SPICE: primary {width}x{height} stride={stride} format={format} shmid={_shmid} data={data:?}"
    );
    state.primary_width = width;
    state.primary_height = height;
    state.primary_stride = stride;
    state.primary_data = data as *mut u8;

    post_frame(state);
}

unsafe extern "C" fn on_display_invalidate(
    _channel: *mut GObject,
    _x: i32,
    _y: i32,
    _w: i32,
    _h: i32,
    user_data: Gpointer,
) {
    let state = &mut *(user_data as *mut SessionState);
    // Leading edge: post immediately if no post is scheduled yet,
    // then arm a 16ms timer to coalesce any further invalidates
    // arriving in this frame window. Trailing edge: if more
    // invalidates arrive after the leading post, post once more
    // when the timer fires.
    state.frame_dirty = true;
    if !state.frame_scheduled {
        state.frame_scheduled = true;
        post_frame(state);
        state.frame_dirty = false;
        g_timeout_add(16, post_frame_debounce_cb, user_data);
    }
}

unsafe extern "C" fn post_frame_debounce_cb(user_data: Gpointer) -> Gboolean {
    // Guard against firing after SpiceHandle was dropped — the SessionState
    // box has been freed but the pending timer still holds its old pointer.
    let current = CURRENT_SESSION.load(Ordering::SeqCst) as Gpointer;
    if current != user_data {
        return 0; // G_SOURCE_REMOVE
    }
    let state = &mut *(user_data as *mut SessionState);
    state.frame_scheduled = false;
    if state.frame_dirty {
        state.frame_dirty = false;
        post_frame(state);
    }
    0 // G_SOURCE_REMOVE
}

// ---------- Clipboard ----------
//
// Four-signal VD-Agent protocol. Only UTF-8 text on the CLIPBOARD
// selection (selection=0) is supported. Other selections (primary,
// secondary) and non-text types are ignored.

/// Guest announces it owns the selection and offers the given types.
/// Request UTF-8 text if it's in the list.
unsafe extern "C" fn on_clipboard_selection_grab(
    channel: *mut GObject,
    selection: u32,
    types: *const u32,
    ntypes: u32,
    user_data: Gpointer,
) {
    let state = &*(user_data as *const SessionState);
    if !state.clipboard_enabled || selection != VD_AGENT_CLIPBOARD_SELECTION_CLIPBOARD {
        return;
    }
    let mut has_text = false;
    for i in 0..ntypes as usize {
        if *types.add(i) == VD_AGENT_CLIPBOARD_UTF8_TEXT {
            has_text = true;
            break;
        }
    }
    if !has_text {
        return;
    }
    spice_main_clipboard_selection_request(
        channel,
        selection,
        VD_AGENT_CLIPBOARD_UTF8_TEXT,
    );
}

/// Guest asks us for clipboard data of a given type. Respond by calling
/// `spice_main_clipboard_selection_notify` with the current host text, and
/// return TRUE. Return FALSE to tell the guest we have nothing.
unsafe extern "C" fn on_clipboard_selection_request(
    channel: *mut GObject,
    selection: u32,
    type_: u32,
    user_data: Gpointer,
) -> Gboolean {
    let state = &*(user_data as *const SessionState);
    if !state.clipboard_enabled
        || selection != VD_AGENT_CLIPBOARD_SELECTION_CLIPBOARD
        || type_ != VD_AGENT_CLIPBOARD_UTF8_TEXT
    {
        return 0;
    }
    let text_ptr = clipboard_bridge_get_host_text();
    if text_ptr.is_null() {
        return 0;
    }
    let bytes = CStr::from_ptr(text_ptr).to_bytes();
    spice_main_clipboard_selection_notify(
        channel,
        selection,
        VD_AGENT_CLIPBOARD_UTF8_TEXT,
        bytes.as_ptr(),
        bytes.len(),
    );
    clipboard_bridge_free(text_ptr);
    1
}

/// Guest is delivering clipboard data we requested via -grab. Push it
/// onto the host clipboard.
unsafe extern "C" fn on_clipboard_selection_data(
    _channel: *mut GObject,
    selection: u32,
    type_: u32,
    data: *const u8,
    size: u32,
    user_data: Gpointer,
) {
    let state = &*(user_data as *const SessionState);
    if !state.clipboard_enabled
        || selection != VD_AGENT_CLIPBOARD_SELECTION_CLIPBOARD
        || type_ != VD_AGENT_CLIPBOARD_UTF8_TEXT
        || data.is_null()
        || size == 0
    {
        return;
    }
    let slice = std::slice::from_raw_parts(data, size as usize);
    // The guest may or may not NUL-terminate. Build a NUL-terminated
    // CString after stripping any trailing NUL bytes.
    let trimmed = match slice.iter().position(|&b| b == 0) {
        Some(p) => &slice[..p],
        None => slice,
    };
    if let Ok(cstr) = CString::new(trimmed) {
        clipboard_bridge_set_host_text(cstr.as_ptr());
    }
}

/// Guest released the selection; nothing to do — the host retains its
/// own clipboard regardless.
unsafe extern "C" fn on_clipboard_selection_release(
    _channel: *mut GObject,
    _selection: u32,
    _user_data: Gpointer,
) {
}

/// Host clipboard changed — announce to the guest that we own the
/// selection and have UTF-8 text available. The guest will follow up
/// with a -request signal when it wants the data.
unsafe extern "C" fn on_host_clipboard_changed(
    _utf8: *const std::os::raw::c_char,
    _user_data: *mut std::ffi::c_void,
) {
    let state_ptr = CURRENT_SESSION.load(Ordering::SeqCst);
    if state_ptr.is_null() {
        return;
    }
    let state = &*state_ptr;
    if !state.clipboard_enabled {
        return;
    }
    let Some(main) = state.main_channel else { return };
    let types = [VD_AGENT_CLIPBOARD_UTF8_TEXT];
    spice_main_clipboard_selection_grab(
        main,
        VD_AGENT_CLIPBOARD_SELECTION_CLIPBOARD,
        types.as_ptr(),
        types.len() as u32,
    );
}

unsafe fn post_frame(state: &SessionState) {
    log::debug!(
        "post_frame: data={:?} w={} h={}",
        state.primary_data, state.primary_width, state.primary_height
    );
    if state.primary_data.is_null() || state.primary_width <= 0 || state.primary_height <= 0 {
        log::warn!(
            "post_frame: skipping — data_null={} w={} h={}",
            state.primary_data.is_null(), state.primary_width, state.primary_height
        );
        return;
    }
    display_item_post_frame(
        state.primary_data,
        state.primary_width,
        state.primary_height,
        state.primary_stride,
    );
    log::debug!("post_frame: display_item_post_frame returned");
}
