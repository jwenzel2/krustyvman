// Raw FFI declarations for GLib, GObject, and spice-client-glib-2.0.
//
// Only the subset we actually use. No GTK — only glib + gobject + SPICE.

#![allow(non_camel_case_types, dead_code)]

use std::ffi::{c_char, c_int, c_uint, c_void, CString};
use std::os::raw::c_long;

pub type Gsize = usize;

pub type GType = usize;
pub type Gboolean = c_int;
pub type Guint = c_uint;
pub type Gpointer = *mut c_void;
pub type GCallback = Option<unsafe extern "C" fn()>;

#[repr(C)]
pub struct GMainLoop {
    _p: [u8; 0],
}
#[repr(C)]
pub struct GMainContext {
    _p: [u8; 0],
}
#[repr(C)]
pub struct GObject {
    _p: [u8; 0],
}
#[repr(C)]
pub struct GError {
    pub domain: u32,
    pub code: c_int,
    pub message: *mut c_char,
}
#[repr(C)]
pub struct GSource {
    _p: [u8; 0],
}
#[repr(C)]
pub struct GPtrArray {
    pub pdata: *mut Gpointer,
    pub len: Guint,
}

#[repr(C)]
#[derive(Default)]
pub struct GValue {
    g_type: GType,
    data: [u64; 2],
}

const G_TYPE_STRING: GType = 16 << 2;
const G_TYPE_UINT: GType = 7 << 2;
pub const G_TYPE_BOOLEAN: GType = 5 << 2;

// ---------- GLib ----------

#[link(name = "glib-2.0")]
unsafe extern "C" {
    pub fn g_main_loop_new(ctx: *mut GMainContext, is_running: Gboolean) -> *mut GMainLoop;
    pub fn g_main_loop_run(loop_: *mut GMainLoop);
    pub fn g_main_loop_quit(loop_: *mut GMainLoop);
    pub fn g_main_loop_unref(loop_: *mut GMainLoop);
    pub fn g_main_context_new() -> *mut GMainContext;
    pub fn g_main_context_push_thread_default(ctx: *mut GMainContext);
    pub fn g_main_context_pop_thread_default(ctx: *mut GMainContext);
    pub fn g_main_context_unref(ctx: *mut GMainContext);
    pub fn g_main_context_invoke(
        ctx: *mut GMainContext,
        function: unsafe extern "C" fn(Gpointer) -> Gboolean,
        data: Gpointer,
    );
    pub fn g_idle_add(
        function: unsafe extern "C" fn(Gpointer) -> Gboolean,
        data: Gpointer,
    ) -> Guint;
    pub fn g_timeout_add_seconds(
        interval: Guint,
        function: unsafe extern "C" fn(Gpointer) -> Gboolean,
        data: Gpointer,
    ) -> Guint;
    pub fn g_timeout_add(
        interval: Guint,
        function: unsafe extern "C" fn(Gpointer) -> Gboolean,
        data: Gpointer,
    ) -> Guint;
    pub fn g_timeout_source_new_seconds(interval: Guint) -> *mut GSource;
    pub fn g_source_set_callback(
        source: *mut GSource,
        func: unsafe extern "C" fn(Gpointer) -> Gboolean,
        data: Gpointer,
        notify: Gpointer,
    );
    pub fn g_source_attach(source: *mut GSource, context: *mut GMainContext) -> Guint;
    pub fn g_source_unref(source: *mut GSource);
    pub fn g_free(mem: Gpointer);
    pub fn g_error_free(err: *mut GError);
}

// ---------- GObject ----------

#[link(name = "gobject-2.0")]
unsafe extern "C" {
    pub fn g_value_init(value: *mut GValue, g_type: GType) -> *mut GValue;
    pub fn g_value_unset(value: *mut GValue);
    pub fn g_value_set_string(value: *mut GValue, v_string: *const c_char);
    pub fn g_value_set_uint(value: *mut GValue, v_uint: c_uint);
    pub fn g_value_get_boolean(value: *const GValue) -> Gboolean;
    pub fn g_object_set_property(
        object: *mut GObject,
        property_name: *const c_char,
        value: *const GValue,
    );
    pub fn g_object_get_property(
        object: *mut GObject,
        property_name: *const c_char,
        value: *mut GValue,
    );
    pub fn g_object_unref(object: Gpointer);
    pub fn g_signal_connect_data(
        instance: Gpointer,
        detailed_signal: *const c_char,
        c_handler: GCallback,
        data: Gpointer,
        destroy_data: Gpointer,
        connect_flags: c_int,
    ) -> c_long;
    pub fn g_type_check_instance_is_a(instance: Gpointer, iface_type: GType) -> Gboolean;
}

// ---------- SPICE ----------

#[link(name = "spice-client-glib-2.0")]
unsafe extern "C" {
    pub fn spice_session_new() -> *mut GObject;
    pub fn spice_session_connect(session: *mut GObject) -> Gboolean;
    pub fn spice_session_disconnect(session: *mut GObject);

    pub fn spice_channel_connect(channel: *mut GObject) -> Gboolean;
    pub fn spice_channel_get_type() -> GType;
    pub fn spice_display_channel_get_type() -> GType;
    pub fn spice_main_channel_get_type() -> GType;
    pub fn spice_inputs_channel_get_type() -> GType;

    pub fn spice_inputs_key_press(channel: *mut GObject, scancode: c_uint);
    pub fn spice_inputs_key_release(channel: *mut GObject, scancode: c_uint);
    pub fn spice_inputs_button_press(channel: *mut GObject, button: c_int, button_state: c_int);
    pub fn spice_inputs_button_release(channel: *mut GObject, button: c_int, button_state: c_int);
    pub fn spice_inputs_position(
        channel: *mut GObject,
        x: c_int,
        y: c_int,
        display: c_int,
        button_state: c_int,
    );

    // --- Main channel: guest display configuration ---
    pub fn spice_main_channel_update_display(
        channel: *mut GObject,
        id: c_int,
        x: c_int,
        y: c_int,
        width: c_int,
        height: c_int,
        update: Gboolean,
    );
    pub fn spice_main_channel_send_monitor_config(channel: *mut GObject) -> Gboolean;
    pub fn spice_main_channel_update_display_enabled(
        channel: *mut GObject,
        id: c_int,
        enabled: Gboolean,
        update: Gboolean,
    );

    // --- USB device manager ---
    pub fn spice_usb_device_manager_get(
        session: *mut GObject,
        error: *mut *mut GError,
    ) -> *mut GObject;
    pub fn spice_usb_device_manager_get_devices(manager: *mut GObject) -> *mut GPtrArray;
    pub fn spice_usb_device_manager_is_device_connected(
        manager: *mut GObject,
        device: Gpointer,
    ) -> Gboolean;
    pub fn spice_usb_device_manager_connect_device_async(
        manager: *mut GObject,
        device: Gpointer,
        cancellable: Gpointer,
        callback: Option<unsafe extern "C" fn(Gpointer, Gpointer, Gpointer)>,
        user_data: Gpointer,
    );
    pub fn spice_usb_device_manager_disconnect_device(
        manager: *mut GObject,
        device: Gpointer,
    );
    pub fn spice_usb_device_get_description(
        device: Gpointer,
        format: *const c_char,
    ) -> *mut c_char;

    // --- Clipboard (guest clipboard via main channel + vd-agent) ---
    pub fn spice_main_clipboard_selection_grab(
        channel: *mut GObject,
        selection: c_uint,
        types: *const u32,
        ntypes: c_uint,
    );
    pub fn spice_main_clipboard_selection_release(
        channel: *mut GObject,
        selection: c_uint,
    );
    pub fn spice_main_clipboard_selection_notify(
        channel: *mut GObject,
        selection: c_uint,
        type_: u32,
        data: *const u8,
        size: Gsize,
    );
    pub fn spice_main_clipboard_selection_request(
        channel: *mut GObject,
        selection: c_uint,
        type_: u32,
    ) -> Gboolean;
}

// VD-Agent clipboard constants (from spice-protocol vd_agent.h).
pub const VD_AGENT_CLIPBOARD_SELECTION_CLIPBOARD: c_uint = 0;
pub const VD_AGENT_CLIPBOARD_UTF8_TEXT: u32 = 1;

// ---------- Helpers ----------

pub unsafe fn set_string_property(obj: *mut GObject, name: &str, value: &str) {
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

pub unsafe fn set_uint_property(obj: *mut GObject, name: &str, value: u32) {
    let cname = CString::new(name).unwrap();
    let mut gv = GValue::default();
    unsafe {
        g_value_init(&mut gv, G_TYPE_UINT);
        g_value_set_uint(&mut gv, value);
        g_object_set_property(obj, cname.as_ptr(), &gv);
        g_value_unset(&mut gv);
    }
}
