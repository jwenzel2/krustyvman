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
    // Non-property fields.
    spice_handle: Option<spice::SpiceHandle>,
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
            spice_handle: None,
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

        self.as_mut().rust_mut().uri = uri_s.clone();
        self.as_mut().rust_mut().uuid = uuid_s.clone();

        // Diagnose the single most common reason agent features never come
        // online: the VM has no SPICE agent channel in its libvirt XML.
        if !uri_s.is_empty() && !uuid_s.is_empty() {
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
        }

        // If we know the target VM and it isn't running, show the
        // powered-off overlay instead of hanging on "Connecting…" while a
        // SPICE connect tries to reach a port that won't answer.
        if !uri_s.is_empty() && !uuid_s.is_empty() && !domain_is_running(&uri_s, &uuid_s) {
            self.as_mut().set_connected(false);
            self.as_mut()
                .set_status_text(QString::from("Disconnected"));
            return;
        }

        if !uri_s.is_empty() && !uuid_s.is_empty() {
            let qt_thread = self.as_ref().qt_thread();
            self.as_mut()
                .set_status_text(QString::from("Waiting for SPICE…"));
            std::thread::spawn(move || {
                // Even when libvirt already reports a SPICE port, the server
                // may still be coming up. Give it a short settling delay, then
                // poll until the endpoint is visible and connect once.
                std::thread::sleep(std::time::Duration::from_millis(500));
                if let Some((host, port, password)) = wait_for_spice(&uri_s, &uuid_s, 30) {
                    let _ = qt_thread.queue(move |mut qobj| {
                        qobj.as_mut().reconnect_spice(&host, port, &password);
                    });
                } else {
                    let _ = qt_thread.queue(|mut qobj| {
                        qobj.as_mut()
                            .set_status_text(QString::from("No SPICE endpoint"));
                    });
                }
            });
            return;
        }

        match (host_s.as_deref(), port_n) {
            (Some(host), Some(port)) => self.as_mut().reconnect_spice(host, port, &pw_s),
            _ if !uri_s.is_empty() && !uuid_s.is_empty() => {
                self.as_mut()
                    .set_status_text(QString::from("No SPICE endpoint"));
            }
            _ => {
                self.as_mut()
                    .set_status_text(QString::from("Disconnected"));
            }
        }
    }

    fn do_vm_action(
        self: Pin<&mut Self>,
        name: &str,
        f: impl FnOnce(&virt::domain::Domain) -> Result<(), virt::error::Error> + Send + 'static,
    ) {
        let uri = self.as_ref().uri.clone();
        let uuid = self.as_ref().uuid.clone();
        let name = name.to_string();
        std::thread::spawn(move || {
            if let Err(e) = vm_action(&uri, &uuid, f) {
                log::error!("VM action {name} failed: {e}");
            }
        });
    }

    pub fn action_power_on(mut self: Pin<&mut Self>) {
        let uri = self.as_ref().uri.clone();
        let uuid = self.as_ref().uuid.clone();
        let qt_thread = self.as_ref().qt_thread();

        log::info!("action_power_on: uri={uri} uuid={uuid}");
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
                    let msg = format!("Start failed: {e}");
                    let _ = qt_thread.queue(move |mut qobj| {
                        qobj.as_mut().set_status_text(QString::from(&msg));
                    });
                    return;
                }
            }
            let _ = qt_thread.queue(|mut qobj| {
                qobj.as_mut()
                    .set_status_text(QString::from("Waiting for SPICE…"));
            });
            if let Some((host, port, password)) = wait_for_spice(&uri, &uuid, 30) {
                log::info!("VM running, SPICE at {host}:{port} — triggering reconnect");
                let _ = qt_thread.queue(move |mut qobj| {
                    qobj.as_mut().reconnect_spice(&host, port, &password);
                });
            } else {
                log::warn!("VM running but SPICE endpoint not found within timeout");
                let _ = qt_thread.queue(|mut qobj| {
                    qobj.as_mut()
                        .set_status_text(QString::from("No SPICE endpoint"));
                });
            }
        });
    }

    pub fn action_pause(self: Pin<&mut Self>) {
        self.do_vm_action("pause", |d| d.suspend().map(|_| ()));
    }
    pub fn action_resume(self: Pin<&mut Self>) {
        self.do_vm_action("resume", |d| d.resume().map(|_| ()));
    }
    pub fn action_shutdown(self: Pin<&mut Self>) {
        self.do_vm_action("shutdown", |d| d.shutdown().map(|_| ()));
    }
    pub fn action_reboot(self: Pin<&mut Self>) {
        self.do_vm_action("reboot", |d| d.reboot(0).map(|_| ()));
    }
    pub fn action_force_stop(self: Pin<&mut Self>) {
        self.do_vm_action("force_stop", |d| d.destroy().map(|_| ()));
    }

    pub fn action_force_reboot(self: Pin<&mut Self>) {
        let uri = self.as_ref().uri.clone();
        let uuid = self.as_ref().uuid.clone();
        std::thread::spawn(move || {
            let _ = vm_action(&uri, &uuid, |d| d.destroy());
            std::thread::sleep(std::time::Duration::from_millis(400));
            let _ = vm_action(&uri, &uuid, |d| d.create().map(|_| ()));
        });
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
        if width <= 0 || height <= 0 {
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
                qobj.as_mut().set_status_text(QString::from(
                    if ready { "Connected" } else { "Connecting…" },
                ));
            });
        });

        let on_disconnect: spice::DisconnectCallback = Arc::new(move || {
            log::info!("SPICE disconnected");
            let _ = qt_thread_disconnect.queue(move |mut qobj| {
                if qobj.as_ref().session_generation != session_generation {
                    log::debug!(
                        "Ignoring stale SPICE disconnect event for generation {}",
                        session_generation
                    );
                    return;
                }
                qobj.as_mut().set_connected(false);
                qobj.as_mut().set_agent_connected(false);
                qobj.as_mut().set_status_text(QString::from("Disconnected"));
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
