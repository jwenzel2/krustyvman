// ViewerController — QML singleton that drives the SPICE session and
// VM control actions. QML reads status/connection state and invokes
// actions (power on, pause, resume, etc.). Frame data goes directly
// from the SPICE GLib thread to the C++ DisplayItem via
// display_item_post_frame() — no QML involvement.

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;

        include!("cxx-qt-lib/qstringlist.h");
        type QStringList = cxx_qt_lib::QStringList;
    }

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        #[qproperty(QString, status_text)]
        #[qproperty(QString, last_error)]
        #[qproperty(bool, connected)]
        #[qproperty(bool, agent_connected)]
        /// True when the domain XML contains a `<channel type='spicevmc'>`
        /// with the `com.redhat.spice.0` target — the virtio pipe the
        /// guest-side spice-vdagent uses. False means agent-dependent
        /// features will never work until the VM's XML is updated.
        #[qproperty(bool, agent_channel_configured)]
        #[qproperty(bool, share_clipboard)]
        #[qproperty(QStringList, usb_device_descriptions)]
        #[qproperty(QStringList, usb_device_connected)]
        /// Window title requested by the launcher (`--title`), falling back
        /// to "<name> on <hypervisor>" like virt-manager.
        #[qproperty(QString, window_title)]
        #[qproperty(QString, vm_name)]
        /// Live libvirt domain state, polled once a second: one of
        /// "running", "blocked", "paused", "shutdown" (shutting down),
        /// "shutoff", "crashed", "pmsuspended" or "unknown".
        #[qproperty(QString, vm_state)]
        /// True when the domain has a managed-save image ("Save" was used);
        /// Run then restores the saved memory state instead of booting.
        #[qproperty(bool, has_managed_save)]
        /// True while we are waiting for the SPICE endpoint or handshaking.
        #[qproperty(bool, connecting)]
        /// The SPICE server rejected the password — QML shows a prompt and
        /// calls `submitPassword`.
        #[qproperty(bool, auth_required)]
        /// Text consoles (pty serial/console devices) the guest exposes,
        /// as libvirt device aliases (e.g. "serial0") and display labels.
        #[qproperty(QStringList, text_console_aliases)]
        #[qproperty(QStringList, text_console_labels)]
        type ViewerController = super::ViewerControllerRust;

        /// Reads connection params from KV_HOST/KV_PORT/KV_PASSWORD/KV_URI/KV_UUID
        /// env vars (set by main.rs) and starts the SPICE session.
        #[qinvokable]
        fn init(self: Pin<&mut ViewerController>);

        #[qinvokable]
        fn action_power_on(self: Pin<&mut ViewerController>);
        #[qinvokable]
        fn action_pause(self: Pin<&mut ViewerController>);
        #[qinvokable]
        fn action_resume(self: Pin<&mut ViewerController>);
        #[qinvokable]
        fn action_shutdown(self: Pin<&mut ViewerController>);
        #[qinvokable]
        fn action_reboot(self: Pin<&mut ViewerController>);
        #[qinvokable]
        fn action_force_stop(self: Pin<&mut ViewerController>);
        #[qinvokable]
        fn action_force_reboot(self: Pin<&mut ViewerController>);
        #[qinvokable]
        fn action_snapshot(self: Pin<&mut ViewerController>);
        /// Hard reset (virDomainReset) — virt-manager's "Force Reset".
        #[qinvokable]
        fn action_force_reset(self: Pin<&mut ViewerController>);
        /// Managed save: write guest memory to disk and stop the domain.
        #[qinvokable]
        fn action_save(self: Pin<&mut ViewerController>);

        /// Hand a view over to the Krustyvman manager window: "manager",
        /// "details", "snapshots", "clone" or "delete".
        #[qinvokable]
        fn open_in_manager(self: Pin<&mut ViewerController>, view: &QString);

        /// Open the text console at `index` (see `text_console_aliases`) in a
        /// terminal emulator via `virsh console`.
        #[qinvokable]
        fn open_text_console(self: Pin<&mut ViewerController>, index: i32);

        /// Retry the SPICE handshake with a user-supplied password after the
        /// server rejected the stored one.
        #[qinvokable]
        fn submit_password(self: Pin<&mut ViewerController>, password: &QString);

        /// Drop the current SPICE session and connect again.
        #[qinvokable]
        fn reconnect(self: Pin<&mut ViewerController>);

        #[qinvokable]
        fn send_key(self: Pin<&mut ViewerController>, scancode: u32, press: bool);

        /// Send a sequence of XT scancodes as a simultaneous key combo:
        /// press all, then release all in reverse. Used by the "Send Key"
        /// menu (Ctrl-Alt-Del, etc.).
        #[qinvokable]
        fn send_key_combo(self: Pin<&mut ViewerController>, scancodes: &QString);

        /// Ask the guest display agent to resize its primary display to
        /// `width x height` — wired to the "Auto resize VM with window"
        /// toggle in the View menu.
        #[qinvokable]
        fn update_guest_resolution(
            self: Pin<&mut ViewerController>,
            width: i32,
            height: i32,
        );

        /// Re-query the SPICE USB device manager and update the
        /// usb_device_* properties. QML calls this when the USB dialog opens.
        #[qinvokable]
        fn refresh_usb_devices(self: Pin<&mut ViewerController>);

        #[qinvokable]
        fn connect_usb_device(self: Pin<&mut ViewerController>, index: i32);

        #[qinvokable]
        fn disconnect_usb_device(self: Pin<&mut ViewerController>, index: i32);

        /// Toggle host↔guest clipboard sharing. No-op unless spice-vdagent
        /// is connected in the guest — callers should gate on
        /// `agent_connected` in the UI.
        #[qinvokable]
        fn set_share_clipboard_enabled(self: Pin<&mut ViewerController>, enabled: bool);
        #[qinvokable]
        fn send_mouse_position(self: Pin<&mut ViewerController>, x: i32, y: i32, buttons: i32);
        #[qinvokable]
        fn send_mouse_button(self: Pin<&mut ViewerController>, button: i32, press: bool);

        /// Forward a scrollwheel event to the guest. `delta_x`/`delta_y`
        /// are Qt angleDelta values in 1/8-degree units (a standard
        /// mouse notch is ±120). Each accumulated notch maps to one
        /// press+release of SPICE mouse button 4 (up) or 5 (down).
        #[qinvokable]
        fn send_mouse_wheel(
            self: Pin<&mut ViewerController>,
            delta_x: i32,
            delta_y: i32,
        );
    }

    impl cxx_qt::Threading for ViewerController {}
}

use core::pin::Pin;
use std::sync::Arc;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::{QList, QString, QStringList};

use crate::spice;

pub struct ViewerControllerRust {
    status_text: QString,
    last_error: QString,
    connected: bool,
    agent_connected: bool,
    agent_channel_configured: bool,
    share_clipboard: bool,
    usb_device_descriptions: QStringList,
    usb_device_connected: QStringList,
    window_title: QString,
    vm_name: QString,
    vm_state: QString,
    has_managed_save: bool,
    connecting: bool,
    auth_required: bool,
    text_console_aliases: QStringList,
    text_console_labels: QStringList,
    // Non-property fields.
    spice_handle: Option<spice::SpiceHandle>,
    /// Last SPICE endpoint we connected to, for password retries and
    /// manual reconnects.
    last_endpoint: Option<(String, u32, String)>,
    /// Rust-side copy of `text_console_aliases` for lookups.
    console_aliases: Vec<String>,
    uri: String,
    uuid: String,
    session_generation: u64,
    // Sub-notch wheel accumulators (1/8-degree units). High-res trackpads
    // emit small angleDelta values; we emit one SPICE click per ±120.
    wheel_accum_x: i32,
    wheel_accum_y: i32,
}

impl Default for ViewerControllerRust {
    fn default() -> Self {
        Self {
            status_text: QString::from("Connecting…"),
            last_error: QString::default(),
            connected: false,
            agent_connected: false,
            agent_channel_configured: false,
            share_clipboard: false,
            usb_device_descriptions: QStringList::default(),
            usb_device_connected: QStringList::default(),
            window_title: QString::from("Krustyvman Viewer"),
            vm_name: QString::default(),
            vm_state: QString::from("unknown"),
            has_managed_save: false,
            connecting: false,
            auth_required: false,
            text_console_aliases: QStringList::default(),
            text_console_labels: QStringList::default(),
            spice_handle: None,
            last_endpoint: None,
            console_aliases: Vec::new(),
            uri: String::new(),
            uuid: String::new(),
            session_generation: 0,
            wheel_accum_x: 0,
            wheel_accum_y: 0,
        }
    }
}

fn vm_action(
    uri: &str,
    uuid: &str,
    f: impl FnOnce(&virt::domain::Domain) -> Result<(), virt::error::Error>,
) -> Result<(), String> {
    let mut conn =
        virt::connect::Connect::open(Some(uri)).map_err(|e| format!("libvirt connect: {e}"))?;
    let domain = virt::domain::Domain::lookup_by_uuid_string(&conn, uuid)
        .map_err(|e| format!("domain lookup: {e}"))?;
    f(&domain).map_err(|e| format!("{e}"))?;
    let _ = conn.close();
    Ok(())
}

fn extract_attr(tag: &str, key: &str) -> Option<String> {
    for quote in ['"', '\''] {
        let needle = format!("{key}={quote}");
        if let Some(start) = tag.find(&needle) {
            let rest = &tag[start + needle.len()..];
            if let Some(end) = rest.find(quote) {
                return Some(rest[..end].to_string());
            }
        }
    }
    None
}

fn parse_spice_endpoint(xml: &str) -> Option<(String, u32, String)> {
    let mut search_from = 0usize;
    while let Some(rel) = xml[search_from..].find("<graphics") {
        let start = search_from + rel;
        let after = &xml[start..];
        let close = after.find('>')?;
        let tag = &after[..=close];

        if !tag.contains("type='spice'") && !tag.contains("type=\"spice\"") {
            search_from = start + close + 1;
            continue;
        }

        let port_str = extract_attr(tag, "port")?;
        if port_str.is_empty() || port_str == "-1" {
            search_from = start + close + 1;
            continue;
        }
        let port: u32 = port_str.parse().ok()?;

        let mut host = extract_attr(tag, "listen");
        if matches!(host.as_deref(), Some("") | Some("0.0.0.0")) {
            host = None;
        }
        let password = extract_attr(tag, "passwd")
            .or_else(|| extract_attr(tag, "password"))
            .unwrap_or_default();

        return Some((host.unwrap_or_else(|| "127.0.0.1".to_string()), port, password));
    }
    None
}

/// Check whether the domain XML declares a SPICE VD-Agent channel
/// (`<channel type='spicevmc'><target type='virtio' name='com.redhat.spice.0'/>`).
/// Without this channel the guest-side spice-vdagent has no virtio pipe to
/// reach the host, so `agent-connected` on the SPICE main channel stays
/// false forever — a common foot-gun for VMs created before the template
/// gained the channel, or for imported VirtualBox/VMware VMs.
///
/// Also logs the controller/channel fragments so we can see whether libvirt
/// actually materialised the virtio-serial controller the channel needs.
fn domain_has_spicevmc_channel(uri: &str, uuid: &str) -> Option<bool> {
    let mut conn = virt::connect::Connect::open(Some(uri)).ok()?;
    let domain = virt::domain::Domain::lookup_by_uuid_string(&conn, uuid).ok()?;
    let xml = domain.get_xml_desc(0).ok()?;
    let _ = conn.close();
    let has_channel = xml.contains("type='spicevmc'") || xml.contains("type=\"spicevmc\"");
    let has_agent_target = xml.contains("com.redhat.spice.0");
    let has_vio_serial = xml.contains("type='virtio-serial'") || xml.contains("type=\"virtio-serial\"");
    log::info!(
        "VM agent channel check: spicevmc_channel={has_channel} agent_target={has_agent_target} virtio_serial_controller={has_vio_serial}"
    );
    if !has_vio_serial && (has_channel || has_agent_target) {
        log::warn!(
            "VM has a spicevmc channel but no virtio-serial controller in the \
             live XML. libvirt usually auto-adds this — if the VM was edited \
             while running without a full power-cycle, the controller may be \
             missing. Shut down and start the VM (not reboot) to apply."
        );
    }
    Some(has_channel && has_agent_target)
}

fn domain_is_running(uri: &str, uuid: &str) -> bool {
    let Ok(mut conn) = virt::connect::Connect::open(Some(uri)) else {
        return false;
    };
    let running = virt::domain::Domain::lookup_by_uuid_string(&conn, uuid)
        .ok()
        .and_then(|d| d.get_state().ok())
        .map(|(s, _)| matches!(s, 1 | 2 | 3 | 4 | 7))
        .unwrap_or(false);
    let _ = conn.close();
    running
}

/// Map a raw `virDomainState` to the string vocabulary QML uses.
fn state_name(state: u32) -> &'static str {
    match state {
        1 => "running",
        2 => "blocked",
        3 => "paused",
        4 => "shutdown",
        5 => "shutoff",
        6 => "crashed",
        7 => "pmsuspended",
        _ => "unknown",
    }
}

/// States in which the guest has a live display we can attach to.
fn state_is_active(state: &str) -> bool {
    matches!(state, "running" | "blocked" | "paused" | "shutdown" | "pmsuspended")
}

/// Static-ish facts about the domain the viewer shows in its chrome.
struct DomainInfo {
    name: String,
    hypervisor: String,
    /// (alias, label) for every pty-backed serial/console device.
    text_consoles: Vec<(String, String)>,
}

/// Human-readable hypervisor label, as virt-manager prints it in titles
/// ("QEMU/KVM", "QEMU/KVM User session", "Xen", …).
fn hypervisor_label(uri: &str) -> String {
    let scheme = uri.split(':').next().unwrap_or("");
    let driver = scheme.split('+').next().unwrap_or(scheme);
    let session = uri.ends_with("/session");
    let host = uri
        .split("//")
        .nth(1)
        .and_then(|rest| rest.split('/').next())
        .filter(|h| !h.is_empty());
    let base = match driver {
        "qemu" => "QEMU/KVM",
        "xen" => "Xen",
        "lxc" => "LXC",
        "vbox" => "VirtualBox",
        "bhyve" => "bhyve",
        "" => "libvirt",
        other => other,
    };
    let mut label = base.to_string();
    if session {
        label.push_str(" User session");
    }
    if let Some(h) = host {
        label.push_str(": ");
        label.push_str(h);
    }
    label
}

/// Find pty serial/console devices in live domain XML. Only devices that
/// libvirt has given an alias can be opened with `virsh console --devname`.
fn parse_text_consoles(xml: &str) -> Vec<(String, String)> {
    let mut out: Vec<(String, String)> = Vec::new();
    for kind in ["serial", "console"] {
        let open = format!("<{kind} ");
        let close = format!("</{kind}>");
        let mut from = 0usize;
        while let Some(rel) = xml[from..].find(&open) {
            let start = from + rel;
            let Some(end_rel) = xml[start..].find(&close) else { break };
            let block = &xml[start..start + end_rel];
            from = start + end_rel + close.len();

            let tag_end = block.find('>').unwrap_or(block.len());
            let tag = &block[..tag_end];
            if extract_attr(tag, "type").as_deref() != Some("pty") {
                continue;
            }
            let Some(alias) = block
                .find("<alias ")
                .and_then(|i| extract_attr(&block[i..], "name"))
            else {
                continue;
            };
            // <console> usually mirrors serial0 — list each alias once.
            if out.iter().any(|(a, _)| *a == alias) {
                continue;
            }
            let target_type = block
                .find("<target ")
                .and_then(|i| extract_attr(&block[i..], "type"));
            let label = match (kind, target_type.as_deref()) {
                ("serial", _) => format!("Serial {}", out.len() + 1),
                (_, Some("virtio")) => format!("Text Console {} (virtio)", out.len() + 1),
                _ => format!("Text Console {}", out.len() + 1),
            };
            out.push((alias, label));
        }
    }
    out
}

fn fetch_domain_info(uri: &str, uuid: &str) -> Option<DomainInfo> {
    let mut conn = virt::connect::Connect::open(Some(uri)).ok()?;
    let result = (|| {
        let domain = virt::domain::Domain::lookup_by_uuid_string(&conn, uuid).ok()?;
        let name = domain.get_name().ok()?;
        let xml = domain.get_xml_desc(0).unwrap_or_default();
        Some(DomainInfo {
            name,
            hypervisor: hypervisor_label(uri),
            text_consoles: parse_text_consoles(&xml),
        })
    })();
    let _ = conn.close();
    result
}

/// Locate the Krustyvman manager binary: next to the viewer first (cargo
/// target dir / packaged install), then `$PATH`.
fn find_manager_binary() -> std::path::PathBuf {
    if let Ok(exe) = std::env::current_exe() {
        if let Some(dir) = exe.parent() {
            let candidate = dir.join("krustyvman");
            if candidate.is_file() {
                return candidate;
            }
        }
    }
    std::path::PathBuf::from("krustyvman")
}

/// Pick a terminal emulator and the flag it uses to run a command.
/// Konsole first (this is a KDE app), then `$TERMINAL`, then common fallbacks.
fn find_terminal() -> Option<(String, &'static str)> {
    fn on_path(bin: &str) -> bool {
        if bin.contains('/') {
            return std::path::Path::new(bin).is_file();
        }
        std::env::var_os("PATH")
            .map(|paths| std::env::split_paths(&paths).any(|d| d.join(bin).is_file()))
            .unwrap_or(false)
    }
    if on_path("konsole") {
        return Some(("konsole".into(), "-e"));
    }
    if let Ok(t) = std::env::var("TERMINAL") {
        if !t.is_empty() && on_path(&t) {
            return Some((t, "-e"));
        }
    }
    for (bin, flag) in [
        ("kgx", "--"),
        ("gnome-terminal", "--"),
        ("xfce4-terminal", "-x"),
        ("alacritty", "-e"),
        ("kitty", "--"),
        ("foot", "--"),
        ("xterm", "-e"),
    ] {
        if on_path(bin) {
            return Some((bin.into(), flag));
        }
    }
    None
}

fn wait_for_spice(uri: &str, uuid: &str, timeout_secs: u64) -> Option<(String, u32, String)> {
    let deadline = std::time::Instant::now() + std::time::Duration::from_secs(timeout_secs);
    let mut conn = virt::connect::Connect::open(Some(uri)).ok();
    loop {
        if conn.is_none() {
            conn = virt::connect::Connect::open(Some(uri)).ok();
        }
        if let Some(c) = conn.as_mut() {
            if let Ok(domain) = virt::domain::Domain::lookup_by_uuid_string(c, uuid) {
                if let Ok((s, _)) = domain.get_state() {
                    if matches!(s, 1 | 2 | 3 | 4) {
                        if let Ok(xml) = domain.get_xml_desc(1) {
                            if let Some(ep) = parse_spice_endpoint(&xml) {
                                if let Some(mut c) = conn {
                                    let _ = c.close();
                                }
                                return Some(ep);
                            }
                        }
                    }
                }
            }
        }
        if std::time::Instant::now() >= deadline {
            if let Some(mut c) = conn {
                let _ = c.close();
            }
            return None;
        }
        std::thread::sleep(std::time::Duration::from_secs(1));
    }
}

impl qobject::ViewerController {
    fn qt_button_to_spice_button(button: i32) -> i32 {
        match button {
            1 => 1, // Qt.LeftButton -> SPICE left
            2 => 3, // Qt.RightButton -> SPICE right
            4 => 2, // Qt.MiddleButton -> SPICE middle
            _ => 0,
        }
    }

    fn qt_buttons_to_spice_mask(buttons: i32) -> i32 {
        let mut mask = 0;
        if buttons & 1 != 0 {
            mask |= 1; // left
        }
        if buttons & 4 != 0 {
            mask |= 1 << 1; // middle
        }
        if buttons & 2 != 0 {
            mask |= 1 << 2; // right
        }
        mask
    }

    pub fn init(mut self: Pin<&mut Self>) {
        let host_s = std::env::var("KV_HOST").ok();
        let port_n = std::env::var("KV_PORT")
            .ok()
            .and_then(|s| s.parse::<u32>().ok());
        let pw_s = std::env::var("KV_PASSWORD").unwrap_or_default();
        let uri_s = std::env::var("KV_URI").unwrap_or_default();
        let uuid_s = std::env::var("KV_UUID").unwrap_or_default();
        let title_s = std::env::var("KV_TITLE").unwrap_or_default();

        self.as_mut().rust_mut().uri = uri_s.clone();
        self.as_mut().rust_mut().uuid = uuid_s.clone();
        if !title_s.is_empty() {
            self.as_mut().set_window_title(QString::from(&title_s));
        }

        let have_domain = !uri_s.is_empty() && !uuid_s.is_empty();

        if have_domain {
            // Diagnose the single most common reason agent features never
            // come online: the VM has no SPICE agent channel in its XML.
            let has_channel = domain_has_spicevmc_channel(&uri_s, &uuid_s).unwrap_or(true);
            self.as_mut().set_agent_channel_configured(has_channel);
            if !has_channel {
                log::warn!(
                    "VM {uuid_s} has no <channel type='spicevmc'> with target \
                     com.redhat.spice.0 — guest spice-vdagent cannot reach the \
                     host. Agent features (auto-resize, clipboard) will stay \
                     disabled until the domain XML is updated."
                );
            }

            self.as_mut().refresh_domain_info_sync(title_s.is_empty());
            self.as_mut().start_state_poller();

            // If the VM isn't running, show the powered-off page instead of
            // hanging on "Connecting…" against a port that won't answer.
            // The state poller connects automatically once it starts.
            if !domain_is_running(&uri_s, &uuid_s) {
                self.as_mut().set_connected(false);
                self.as_mut().set_status_text(QString::from("Disconnected"));
                return;
            }

            self.as_mut().begin_connect(500);
            return;
        }

        match (host_s.as_deref(), port_n) {
            (Some(host), Some(port)) => self.as_mut().reconnect_spice(host, port, &pw_s),
            _ => {
                self.as_mut()
                    .set_status_text(QString::from("Disconnected"));
            }
        }
    }

    /// Re-read name, title and text consoles from libvirt. Used at startup
    /// (blocking — it's one quick RPC) and after the guest boots, because
    /// pty consoles only get aliases in the live XML.
    fn refresh_domain_info_sync(mut self: Pin<&mut Self>, set_title: bool) {
        let uri = self.as_ref().uri.clone();
        let uuid = self.as_ref().uuid.clone();
        if let Some(info) = fetch_domain_info(&uri, &uuid) {
            self.as_mut().apply_domain_info(info, set_title);
        }
    }

    fn refresh_domain_info_async(self: Pin<&mut Self>) {
        let uri = self.as_ref().uri.clone();
        let uuid = self.as_ref().uuid.clone();
        let qt_thread = self.as_ref().qt_thread();
        std::thread::spawn(move || {
            if let Some(info) = fetch_domain_info(&uri, &uuid) {
                let _ = qt_thread.queue(move |mut qobj| {
                    qobj.as_mut().apply_domain_info(info, false);
                });
            }
        });
    }

    fn apply_domain_info(mut self: Pin<&mut Self>, info: DomainInfo, set_title: bool) {
        self.as_mut().set_vm_name(QString::from(&info.name));
        if set_title {
            let title = format!("{} on {}", info.name, info.hypervisor);
            self.as_mut().set_window_title(QString::from(&title));
        }
        let mut aliases: QList<QString> = QList::default();
        let mut labels: QList<QString> = QList::default();
        for (alias, label) in &info.text_consoles {
            aliases.append(QString::from(alias));
            labels.append(QString::from(label));
        }
        self.as_mut().rust_mut().console_aliases =
            info.text_consoles.iter().map(|(a, _)| a.clone()).collect();
        self.as_mut()
            .set_text_console_aliases(QStringList::from(&aliases));
        self.as_mut()
            .set_text_console_labels(QStringList::from(&labels));
    }

    /// Poll the domain state once a second on a worker thread and push
    /// changes to the GUI thread. Drives the Run/Pause/Shut Down enablement
    /// and auto-connects the console when the guest is started elsewhere
    /// (e.g. from the manager window), like virt-manager does.
    fn start_state_poller(self: Pin<&mut Self>) {
        let uri = self.as_ref().uri.clone();
        let uuid = self.as_ref().uuid.clone();
        let qt_thread = self.as_ref().qt_thread();
        std::thread::spawn(move || {
            let mut conn: Option<virt::connect::Connect> = None;
            let mut last: Option<(&'static str, bool)> = None;
            loop {
                if conn.is_none() {
                    conn = virt::connect::Connect::open(Some(&uri)).ok();
                }
                let mut current = None;
                let mut drop_conn = false;
                if let Some(c) = conn.as_ref() {
                    match virt::domain::Domain::lookup_by_uuid_string(c, &uuid)
                        .and_then(|d| d.get_state().map(|(s, _)| (d, s)))
                    {
                        Ok((d, s)) => {
                            let managed = d.has_managed_save(0).unwrap_or(false);
                            current = Some((state_name(s), managed));
                        }
                        Err(_) => drop_conn = true,
                    }
                }
                if drop_conn {
                    if let Some(mut c) = conn.take() {
                        let _ = c.close();
                    }
                }
                if current.is_some() && current != last {
                    let (state, managed) = current.unwrap();
                    let queued = qt_thread.queue(move |mut qobj| {
                        qobj.as_mut().apply_vm_state(state, managed);
                    });
                    if queued.is_err() {
                        break; // controller destroyed — window closed
                    }
                    last = current;
                }
                std::thread::sleep(std::time::Duration::from_secs(1));
            }
            if let Some(mut c) = conn {
                let _ = c.close();
            }
        });
    }

    fn apply_vm_state(mut self: Pin<&mut Self>, state: &str, managed_save: bool) {
        self.as_mut().set_has_managed_save(managed_save);
        let prev = self.as_ref().vm_state().to_string();
        if prev == state {
            return;
        }
        log::info!("VM state {prev} -> {state}");
        self.as_mut().set_vm_state(QString::from(state));

        let was_active = state_is_active(&prev);
        let now_active = state_is_active(state);
        if now_active && !was_active {
            self.as_mut().refresh_domain_info_async();
            // "unknown" is the pre-first-poll placeholder: init() already
            // decided whether to connect, so only react to real transitions.
            let idle = !*self.as_ref().connected()
                && !*self.as_ref().connecting()
                && !*self.as_ref().auth_required();
            if prev != "unknown" && idle {
                self.as_mut().begin_connect(500);
            }
        } else if !now_active && was_active && !*self.as_ref().connected() {
            self.as_mut().set_connecting(false);
            self.as_mut().set_status_text(QString::from("Disconnected"));
        }
    }

    /// Wait (on a worker thread) for libvirt to publish the SPICE endpoint,
    /// then connect on the GUI thread.
    fn begin_connect(mut self: Pin<&mut Self>, settle_ms: u64) {
        let uri = self.as_ref().uri.clone();
        let uuid = self.as_ref().uuid.clone();
        if uri.is_empty() || uuid.is_empty() {
            return;
        }
        let qt_thread = self.as_ref().qt_thread();
        self.as_mut().set_connecting(true);
        self.as_mut()
            .set_status_text(QString::from("Waiting for SPICE…"));
        std::thread::spawn(move || {
            // Even when libvirt already reports a SPICE port, the server may
            // still be coming up. Give it a short settling delay, then poll
            // until the endpoint is visible and connect once.
            std::thread::sleep(std::time::Duration::from_millis(settle_ms));
            Self::wait_then_connect(qt_thread, &uri, &uuid);
        });
    }

    fn wait_then_connect(
        qt_thread: cxx_qt::CxxQtThread<qobject::ViewerController>,
        uri: &str,
        uuid: &str,
    ) {
        if let Some((host, port, password)) = wait_for_spice(uri, uuid, 30) {
            log::info!("SPICE endpoint at {host}:{port} — connecting");
            let _ = qt_thread.queue(move |mut qobj| {
                qobj.as_mut().reconnect_spice(&host, port, &password);
            });
        } else {
            log::warn!("SPICE endpoint not found within timeout");
            let _ = qt_thread.queue(|mut qobj| {
                qobj.as_mut().set_connecting(false);
                qobj.as_mut()
                    .set_status_text(QString::from("No SPICE endpoint"));
            });
        }
    }

    fn do_vm_action(
        self: Pin<&mut Self>,
        name: &str,
        f: impl FnOnce(&virt::domain::Domain) -> Result<(), virt::error::Error> + Send + 'static,
    ) {
        let uri = self.as_ref().uri.clone();
        let uuid = self.as_ref().uuid.clone();
        let qt_thread = self.as_ref().qt_thread();
        let name = name.to_string();
        std::thread::spawn(move || {
            if let Err(e) = vm_action(&uri, &uuid, f) {
                log::error!("VM action {name} failed: {e}");
                let msg = format!("{name} failed: {e}");
                let _ = qt_thread.queue(move |mut qobj| {
                    qobj.as_mut().set_last_error(QString::from(&msg));
                });
            }
        });
    }

    pub fn action_power_on(mut self: Pin<&mut Self>) {
        let uri = self.as_ref().uri.clone();
        let uuid = self.as_ref().uuid.clone();
        let qt_thread = self.as_ref().qt_thread();

        log::info!("action_power_on: uri={uri} uuid={uuid}");
        self.as_mut().set_last_error(QString::default());
        self.as_mut().set_auth_required(false);
        self.as_mut().set_connecting(true);
        self.as_mut()
            .set_status_text(QString::from("Starting VM…"));

        std::thread::spawn(move || {
            // Treat "already running" as success — the user often hits Power
            // On to force a reconnect against a VM that's up but whose SPICE
            // handshake stalled. Any other error is a real failure.
            match vm_action(&uri, &uuid, |d| d.create().map(|_| ())) {
                Ok(()) => log::info!("power_on: domain.create() succeeded"),
                Err(e) if e.contains("already") || e.contains("running") => {
                    log::info!("power_on: domain already running, proceeding to reconnect: {e}");
                }
                Err(e) => {
                    log::error!("power_on failed: {e}");
                    let msg = format!("Could not start the virtual machine: {e}");
                    let _ = qt_thread.queue(move |mut qobj| {
                        qobj.as_mut().set_connecting(false);
                        qobj.as_mut().set_last_error(QString::from(&msg));
                        qobj.as_mut().set_status_text(QString::from("Start failed"));
                    });
                    return;
                }
            }
            let _ = qt_thread.queue(|mut qobj| {
                qobj.as_mut()
                    .set_status_text(QString::from("Waiting for SPICE…"));
            });
            Self::wait_then_connect(qt_thread, &uri, &uuid);
        });
    }

    pub fn action_pause(self: Pin<&mut Self>) {
        self.do_vm_action("Pause", |d| d.suspend().map(|_| ()));
    }
    pub fn action_resume(self: Pin<&mut Self>) {
        self.do_vm_action("Resume", |d| d.resume().map(|_| ()));
    }
    pub fn action_shutdown(self: Pin<&mut Self>) {
        self.do_vm_action("Shut down", |d| d.shutdown().map(|_| ()));
    }
    pub fn action_reboot(self: Pin<&mut Self>) {
        self.do_vm_action("Reboot", |d| d.reboot(0).map(|_| ()));
    }
    pub fn action_force_stop(self: Pin<&mut Self>) {
        self.do_vm_action("Force off", |d| d.destroy().map(|_| ()));
    }

    /// Power-cycle: destroy then start. Kept for callers of the old
    /// "Force Reboot" action; the UI now uses `action_force_reset`, which
    /// falls back to this when the hypervisor can't reset in place.
    pub fn action_force_reboot(self: Pin<&mut Self>) {
        let uri = self.as_ref().uri.clone();
        let uuid = self.as_ref().uuid.clone();
        std::thread::spawn(move || {
            let _ = vm_action(&uri, &uuid, |d| d.destroy());
            std::thread::sleep(std::time::Duration::from_millis(400));
            let _ = vm_action(&uri, &uuid, |d| d.create().map(|_| ()));
        });
    }

    pub fn action_force_reset(self: Pin<&mut Self>) {
        let uri = self.as_ref().uri.clone();
        let uuid = self.as_ref().uuid.clone();
        let qt_thread = self.as_ref().qt_thread();
        std::thread::spawn(move || {
            if let Err(e) = vm_action(&uri, &uuid, |d| d.reset().map(|_| ())) {
                log::warn!("reset failed ({e}); falling back to destroy+create");
                let _ = vm_action(&uri, &uuid, |d| d.destroy());
                std::thread::sleep(std::time::Duration::from_millis(400));
                if let Err(e) = vm_action(&uri, &uuid, |d| d.create().map(|_| ())) {
                    let msg = format!("Force reset failed: {e}");
                    let _ = qt_thread.queue(move |mut qobj| {
                        qobj.as_mut().set_last_error(QString::from(&msg));
                    });
                }
            }
        });
    }

    pub fn action_save(self: Pin<&mut Self>) {
        self.do_vm_action("Save", |d| d.managed_save(0).map(|_| ()));
    }

    pub fn open_in_manager(mut self: Pin<&mut Self>, view: &QString) {
        let view = view.to_string();
        let uri = self.as_ref().uri.clone();
        let uuid = self.as_ref().uuid.clone();
        let bin = find_manager_binary();
        log::info!("open_in_manager: {} --show {view}", bin.display());
        let mut cmd = std::process::Command::new(&bin);
        cmd.arg("--show").arg(&view);
        if !uri.is_empty() {
            cmd.arg("--uri").arg(&uri);
        }
        if !uuid.is_empty() {
            cmd.arg("--uuid").arg(&uuid);
        }
        if let Err(e) = cmd.spawn() {
            let msg = format!("Could not open Krustyvman ({}): {e}", bin.display());
            log::error!("{msg}");
            self.as_mut().set_last_error(QString::from(&msg));
        }
    }

    pub fn open_text_console(mut self: Pin<&mut Self>, index: i32) {
        let Some(alias) = usize::try_from(index)
            .ok()
            .and_then(|i| self.as_ref().console_aliases.get(i).cloned())
        else {
            return;
        };
        let Some((term, flag)) = find_terminal() else {
            self.as_mut().set_last_error(QString::from(
                "No terminal emulator found. Install Konsole to use text consoles.",
            ));
            return;
        };
        let uri = self.as_ref().uri.clone();
        let uuid = self.as_ref().uuid.clone();
        let mut cmd = std::process::Command::new(&term);
        cmd.arg(flag)
            .arg("virsh")
            .arg("-c")
            .arg(&uri)
            .arg("console")
            .arg(&uuid)
            .arg("--devname")
            .arg(&alias);
        log::info!("open_text_console: {term} {flag} virsh -c {uri} console {uuid} --devname {alias}");
        if let Err(e) = cmd.spawn() {
            let msg = format!("Could not open text console with {term}: {e}");
            self.as_mut().set_last_error(QString::from(&msg));
        }
    }

    pub fn submit_password(mut self: Pin<&mut Self>, password: &QString) {
        let Some((host, port, _)) = self.as_ref().last_endpoint.clone() else {
            return;
        };
        self.as_mut().set_auth_required(false);
        self.as_mut().reconnect_spice(&host, port, &password.to_string());
    }

    pub fn reconnect(mut self: Pin<&mut Self>) {
        self.as_mut().set_last_error(QString::default());
        self.as_mut().set_auth_required(false);
        if !self.as_ref().uri.is_empty() && !self.as_ref().uuid.is_empty() {
            self.as_mut().begin_connect(0);
        } else if let Some((host, port, pw)) = self.as_ref().last_endpoint.clone() {
            self.as_mut().reconnect_spice(&host, port, &pw);
        }
    }

    pub fn action_snapshot(self: Pin<&mut Self>) {
        let uri = self.as_ref().uri.clone();
        let uuid = self.as_ref().uuid.clone();
        std::thread::spawn(move || {
            let ts = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap_or_default()
                .as_secs();
            let name = format!("snap-{ts}");
            let xml = format!("<domainsnapshot><name>{name}</name></domainsnapshot>");
            if let Err(e) = vm_action(&uri, &uuid, |d| {
                virt::domain_snapshot::DomainSnapshot::create_xml(d, &xml, 0).map(|_| ())
            }) {
                log::error!("snapshot failed: {e}");
            } else {
                log::info!("snapshot {name} created");
                let signal_path = format!("/tmp/krustyvman-snap-{uuid}");
                let _ = std::fs::write(&signal_path, ts.to_string());
            }
        });
    }

    pub fn send_key(self: Pin<&mut Self>, scancode: u32, press: bool) {
        if let Some(handle) = &self.as_ref().spice_handle {
            handle.send_key(scancode, press);
        }
    }

    /// Parse a space-separated list of hex XT scancodes, press them all in
    /// order, then release in reverse. Example input: "0x1d 0x38 0xe053"
    /// (Ctrl+Alt+Del).
    pub fn send_key_combo(self: Pin<&mut Self>, scancodes: &QString) {
        let s = scancodes.to_string();
        let codes: Vec<u32> = s
            .split_whitespace()
            .filter_map(|tok| {
                let t = tok.trim_start_matches("0x").trim_start_matches("0X");
                u32::from_str_radix(t, 16).ok()
            })
            .collect();
        if codes.is_empty() {
            return;
        }
        let Some(handle) = &self.as_ref().spice_handle else {
            return;
        };
        for &code in &codes {
            handle.send_key(code, true);
        }
        for &code in codes.iter().rev() {
            handle.send_key(code, false);
        }
    }

    pub fn update_guest_resolution(self: Pin<&mut Self>, width: i32, height: i32) {
        // spice-gtk asserts agent_connected in send_monitor_config; resizes
        // only travel through spice-vdagent.
        if width <= 0 || height <= 0 || !*self.as_ref().agent_connected() {
            return;
        }
        if let Some(handle) = &self.as_ref().spice_handle {
            handle.update_guest_resolution(width, height);
        }
    }

    pub fn refresh_usb_devices(mut self: Pin<&mut Self>) {
        if self.as_ref().spice_handle.is_none() {
            self.as_mut()
                .set_usb_device_descriptions(QStringList::default());
            self.as_mut()
                .set_usb_device_connected(QStringList::default());
            return;
        }
        let devices = self
            .as_mut()
            .rust_mut()
            .spice_handle
            .as_mut()
            .unwrap()
            .list_usb_devices();
        let mut desc_list: QList<QString> = QList::default();
        let mut conn_list: QList<QString> = QList::default();
        for d in &devices {
            desc_list.append(QString::from(&d.description));
            conn_list.append(QString::from(if d.connected { "1" } else { "0" }));
        }
        self.as_mut()
            .set_usb_device_descriptions(QStringList::from(&desc_list));
        self.as_mut()
            .set_usb_device_connected(QStringList::from(&conn_list));
    }

    pub fn connect_usb_device(mut self: Pin<&mut Self>, index: i32) {
        if index < 0 {
            return;
        }
        if let Some(handle) = self.as_mut().rust_mut().spice_handle.as_mut() {
            handle.connect_usb_device(index as usize);
        }
    }

    pub fn disconnect_usb_device(mut self: Pin<&mut Self>, index: i32) {
        if index < 0 {
            return;
        }
        if let Some(handle) = self.as_mut().rust_mut().spice_handle.as_mut() {
            handle.disconnect_usb_device(index as usize);
        }
    }

    pub fn set_share_clipboard_enabled(mut self: Pin<&mut Self>, enabled: bool) {
        if let Some(handle) = self.as_mut().rust_mut().spice_handle.as_mut() {
            handle.set_clipboard_enabled(enabled);
        }
        self.as_mut().set_share_clipboard(enabled);
    }

    /// Drop the old SPICE handle and connect to a new host:port.
    fn reconnect_spice(mut self: Pin<&mut Self>, host: &str, port: u32, password: &str) {
        // Drop old session.
        self.as_mut().rust_mut().spice_handle = None;
        self.as_mut().rust_mut().session_generation += 1;
        self.as_mut().rust_mut().last_endpoint =
            Some((host.to_string(), port, password.to_string()));
        self.as_mut().set_connecting(true);
        self.as_mut().set_auth_required(false);
        let session_generation = self.as_ref().session_generation;

        // New session: we don't know the agent state yet, clear it so the
        // "Auto resize VM with window" action greys out until the guest
        // agent comes online. Clipboard sharing also resets — the new
        // session has no existing grab.
        self.as_mut().set_agent_connected(false);
        self.as_mut().set_share_clipboard(false);

        let qt_thread = self.as_ref().qt_thread();
        let qt_thread_input = qt_thread.clone();
        let qt_thread_disconnect = qt_thread.clone();
        let qt_thread_agent = qt_thread.clone();

        let on_input: spice::InputReadyCallback = Arc::new(move |ready| {
            log::debug!("SPICE inputs channel ready={ready}");
            let _ = qt_thread_input.queue(move |mut qobj| {
                if qobj.as_ref().session_generation != session_generation {
                    log::debug!(
                        "Ignoring stale SPICE input-ready event for generation {}",
                        session_generation
                    );
                    return;
                }
                qobj.as_mut().set_connected(ready);
                if ready {
                    qobj.as_mut().set_connecting(false);
                    qobj.as_mut().set_last_error(QString::default());
                }
                qobj.as_mut().set_status_text(QString::from(
                    if ready { "Connected" } else { "Connecting…" },
                ));
            });
        });

        let on_disconnect: spice::DisconnectCallback = Arc::new(move |event| {
            log::info!("SPICE disconnected (event {event})");
            let _ = qt_thread_disconnect.queue(move |mut qobj| {
                if qobj.as_ref().session_generation != session_generation {
                    log::debug!(
                        "Ignoring stale SPICE disconnect event for generation {}",
                        session_generation
                    );
                    return;
                }
                qobj.as_mut().set_connected(false);
                qobj.as_mut().set_connecting(false);
                qobj.as_mut().set_agent_connected(false);
                if event == spice::CHANNEL_ERROR_AUTH {
                    qobj.as_mut().set_auth_required(true);
                    qobj.as_mut()
                        .set_status_text(QString::from("Authentication required"));
                } else {
                    qobj.as_mut().set_status_text(QString::from("Disconnected"));
                }
            });
        });

        let on_agent: spice::AgentStateCallback = Arc::new(move |ready| {
            log::info!("SPICE agent connected={ready}");
            let _ = qt_thread_agent.queue(move |mut qobj| {
                if qobj.as_ref().session_generation != session_generation {
                    return;
                }
                qobj.as_mut().set_agent_connected(ready);
            });
        });

        let handle = spice::connect(host, port, password, on_input, on_disconnect, on_agent);
        self.as_mut().rust_mut().spice_handle = Some(handle);
        self.as_mut().set_connected(false);
        self.as_mut()
            .set_status_text(QString::from("Connecting…"));
    }

    pub fn send_mouse_position(self: Pin<&mut Self>, x: i32, y: i32, buttons: i32) {
        if let Some(handle) = &self.as_ref().spice_handle {
            handle.send_mouse_motion(x, y, Self::qt_buttons_to_spice_mask(buttons));
        }
    }

    pub fn send_mouse_button(self: Pin<&mut Self>, button: i32, press: bool) {
        if let Some(handle) = &self.as_ref().spice_handle {
            let spice_button = Self::qt_button_to_spice_button(button);
            if spice_button != 0 {
                handle.send_mouse_button(spice_button, press);
            }
        }
    }

    pub fn send_mouse_wheel(mut self: Pin<&mut Self>, delta_x: i32, delta_y: i32) {
        // One notch == 120 angleDelta units; SPICE wants one press+release
        // per notch on button 4 (up) / 5 (down) vertically, 6 (left) / 7
        // (right) horizontally. Accumulate sub-notch deltas from high-res
        // scrollwheels so a slow scroll still produces clicks eventually.
        const NOTCH: i32 = 120;

        let (nx, ny) = {
            let mut r = self.as_mut().rust_mut();
            r.wheel_accum_x += delta_x;
            r.wheel_accum_y += delta_y;
            let nx = r.wheel_accum_x / NOTCH;
            let ny = r.wheel_accum_y / NOTCH;
            r.wheel_accum_x -= nx * NOTCH;
            r.wheel_accum_y -= ny * NOTCH;
            (nx, ny)
        };

        if nx == 0 && ny == 0 {
            return;
        }

        let Some(handle) = &self.as_ref().spice_handle else {
            return;
        };

        let click = |btn: i32, times: i32| {
            for _ in 0..times {
                handle.send_mouse_button(btn, true);
                handle.send_mouse_button(btn, false);
            }
        };

        // Qt angleDelta positive == scroll up / away from user == SPICE btn 4.
        if ny > 0 {
            click(4, ny);
        } else if ny < 0 {
            click(5, -ny);
        }
        if nx > 0 {
            click(6, nx);
        } else if nx < 0 {
            click(7, -nx);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn text_consoles_from_live_xml() {
        let xml = r#"<domain><devices>
            <serial type='pty'><source path='/dev/pts/3'/><target type='isa-serial' port='0'/><alias name='serial0'/></serial>
            <serial type='file'><source path='/tmp/log'/><alias name='serial1'/></serial>
            <console type='pty' tty='/dev/pts/3'><target type='serial' port='0'/><alias name='serial0'/></console>
            <console type='pty'><target type='virtio' port='1'/><alias name='console1'/></console>
        </devices></domain>"#;
        let consoles = parse_text_consoles(xml);
        assert_eq!(
            consoles,
            vec![
                ("serial0".to_string(), "Serial 1".to_string()),
                ("console1".to_string(), "Text Console 2 (virtio)".to_string()),
            ]
        );
    }

    #[test]
    fn inactive_xml_has_no_openable_consoles() {
        // Without a running guest libvirt assigns no aliases.
        let xml = "<serial type='pty'><target port='0'/></serial>";
        assert!(parse_text_consoles(xml).is_empty());
    }

    #[test]
    fn hypervisor_labels() {
        assert_eq!(hypervisor_label("qemu:///system"), "QEMU/KVM");
        assert_eq!(hypervisor_label("qemu:///session"), "QEMU/KVM User session");
        assert_eq!(hypervisor_label("qemu+ssh://root@box/system"), "QEMU/KVM: root@box");
    }

    #[test]
    fn state_names() {
        assert_eq!(state_name(1), "running");
        assert_eq!(state_name(3), "paused");
        assert_eq!(state_name(5), "shutoff");
        assert!(state_is_active("paused"));
        assert!(!state_is_active("shutoff"));
    }
}
