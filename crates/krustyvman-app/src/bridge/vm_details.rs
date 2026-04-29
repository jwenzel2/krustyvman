// Phase 2 slice 3: VmDetails bridge — per-VM detail page backing QObject.
//
// Exposed as a QML singleton so the details page can be pushed and popped
// without plumbing object instances through navigation arguments. QML
// invokes `VmDetails.loadFromUuid(uri, uuid)` when a row is activated; the
// backing XML is fetched + parsed + fanned out into a batch of Q_PROPERTYs
// (scalar fields) and parallel QStringLists (disks, NICs).
//
// The parallel-array shape for disks/NICs mirrors AppController's VM list:
// QML iterates via Repeater indexed by row. A real sub-list-model is only
// worth it once per-row granularity matters.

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
        #[qproperty(QString, name)]
        #[qproperty(QString, uuid)]
        #[qproperty(QString, os_type)]
        #[qproperty(QString, arch)]
        #[qproperty(QString, firmware)]
        #[qproperty(QString, cpu_mode)]
        #[qproperty(QString, cpu_model)]
        #[qproperty(u32, vcpus)]
        #[qproperty(u64, memory_kib)]
        #[qproperty(QString, last_error)]
        #[qproperty(bool, loaded)]
        // Disks: parallel arrays, same length.
        #[qproperty(QStringList, disk_targets)]
        #[qproperty(QStringList, disk_sources)]
        #[qproperty(QStringList, disk_buses)]
        #[qproperty(QStringList, disk_types)]
        // Networks: parallel arrays, same length.
        #[qproperty(QStringList, net_macs)]
        #[qproperty(QStringList, net_types)]
        #[qproperty(QStringList, net_sources)]
        #[qproperty(QStringList, net_models)]
        #[qproperty(QString, raw_xml)]
        // OS name from libosinfo (e.g. "Fedora 40")
        #[qproperty(QString, os_name)]
        // Boot order: list of labels ("Hard Disk", "CD-ROM", …)
        #[qproperty(QStringList, boot_order)]
        // Graphics
        #[qproperty(QString, graphics_type)]
        #[qproperty(QString, graphics_port)]
        #[qproperty(QString, graphics_listen)]
        // Video
        #[qproperty(QString, video_model)]
        #[qproperty(QString, video_details)]
        // Sound
        #[qproperty(QString, sound_model)]
        // TPM
        #[qproperty(QString, tpm_model)]
        #[qproperty(QString, tpm_version)]
        // Filesystems: parallel arrays
        #[qproperty(QStringList, fs_sources)]
        #[qproperty(QStringList, fs_targets)]
        #[qproperty(QStringList, fs_drivers)]
        // CPU pinning: parallel arrays
        #[qproperty(QStringList, pin_vcpus)]
        #[qproperty(QStringList, pin_cpusets)]
        #[qproperty(QString, emulatorpin)]
        // Host devices: parallel arrays
        #[qproperty(QStringList, hostdev_names)]
        #[qproperty(QStringList, hostdev_types)]
        // Serial/console ports
        #[qproperty(QStringList, serial_names)]
        #[qproperty(QStringList, serial_details)]
        // Channels (spice agent, guest agent, etc.)
        #[qproperty(QStringList, channel_names)]
        #[qproperty(QStringList, channel_details)]
        // Input devices
        #[qproperty(QStringList, input_names)]
        // Controllers
        #[qproperty(QStringList, controller_names)]
        // Misc scalar devices
        #[qproperty(QString, rng_backend)]
        #[qproperty(QString, watchdog_model)]
        #[qproperty(QString, watchdog_action)]
        #[qproperty(QString, memballoon)]
        type VmDetails = super::VmDetailsRust;

        #[qinvokable]
        fn load_from_uuid(self: Pin<&mut VmDetails>, uri: &QString, uuid: &QString);

        #[qinvokable]
        fn clear(self: Pin<&mut VmDetails>);

        /// Fetch the live domain XML into `raw_xml` for the editor.
        #[qinvokable]
        fn load_xml(self: Pin<&mut VmDetails>, uri: &QString, uuid: &QString);

        /// Redefine the domain from `xml` (via `virDomainDefineXML`) and
        /// refresh the parsed details on success.
        #[qinvokable]
        fn save_xml(self: Pin<&mut VmDetails>, uri: &QString, xml: &QString);

        /// Attach a new disk to the currently loaded VM. If
        /// `create_new` is true, a qcow2 file of `size_gib` GiB is
        /// created at `source_file` before attachment. On success the
        /// parsed details are reloaded.
        #[qinvokable]
        fn add_disk(
            self: Pin<&mut VmDetails>,
            uri: &QString,
            source_file: &QString,
            target_dev: &QString,
            bus: &QString,
            device_type: &QString,
            driver_type: &QString,
            create_new: bool,
            size_gib: u64,
        );

        /// Remove a disk identified by `target_dev` (e.g. "vdb"). On
        /// success the parsed details are reloaded.
        #[qinvokable]
        fn remove_disk(self: Pin<&mut VmDetails>, uri: &QString, target_dev: &QString);

        /// Attach a new NIC to the currently loaded VM. An empty
        /// `mac_address` lets libvirt auto-generate one.
        #[qinvokable]
        fn add_network(
            self: Pin<&mut VmDetails>,
            uri: &QString,
            source_network: &QString,
            model_type: &QString,
            mac_address: &QString,
        );

        /// Remove a NIC identified by `mac_address`. On success the
        /// parsed details are reloaded.
        #[qinvokable]
        fn remove_network(self: Pin<&mut VmDetails>, uri: &QString, mac_address: &QString);

        /// Change the source of an existing NIC (identified by MAC) to
        /// a different virtual network / bridge / macvtap device.
        /// `source_type` is one of "network" / "bridge" / "macvtap" /
        /// "vdpa". On success the parsed details are reloaded.
        #[qinvokable]
        fn change_network_source(
            self: Pin<&mut VmDetails>,
            uri: &QString,
            mac_address: &QString,
            source_type: &QString,
            source_value: &QString,
        );

        /// Attach a host PCI or USB device to the currently loaded VM.
        /// `address_key` is the stable identifier produced by
        /// `HostdevInfo::address_key` (e.g. "pci:0x0000:0x03:0x00:0x0"
        /// or "usb:0x1d6b:0x0002"). `display_name` is just stored for
        /// UX and has no XML effect.
        #[qinvokable]
        fn add_hostdev(
            self: Pin<&mut VmDetails>,
            uri: &QString,
            address_key: &QString,
            display_name: &QString,
        );

        /// Apply general config changes (vCPUs, memory MiB, CPU mode,
        /// optional custom CPU model). Empty `cpu_model` is treated as
        /// None (only relevant when `cpu_mode` is "custom"). On success
        /// the parsed details are reloaded.
        #[qinvokable]
        fn apply_config(
            self: Pin<&mut VmDetails>,
            uri: &QString,
            vcpus: u32,
            memory_mib: u64,
            cpu_mode: &QString,
            cpu_model: &QString,
        );

        // --- Display & Media ---

        #[qinvokable]
        fn set_graphics(self: Pin<&mut VmDetails>, uri: &QString, graphics_type: &QString);

        #[qinvokable]
        fn set_video(self: Pin<&mut VmDetails>, uri: &QString, model: &QString, accel3d: bool);

        #[qinvokable]
        fn set_sound(self: Pin<&mut VmDetails>, uri: &QString, model: &QString);

        // --- Boot & Firmware ---

        /// `devices` is a comma-separated list of boot device strings
        /// e.g. "hd,cdrom,network".
        #[qinvokable]
        fn apply_boot_order(self: Pin<&mut VmDetails>, uri: &QString, devices: &QString);

        #[qinvokable]
        fn apply_firmware(self: Pin<&mut VmDetails>, uri: &QString, firmware: &QString);

        // --- Security & Misc Devices ---

        #[qinvokable]
        fn set_tpm(self: Pin<&mut VmDetails>, uri: &QString, model: &QString);

        #[qinvokable]
        fn set_rng(self: Pin<&mut VmDetails>, uri: &QString, backend: &QString);

        #[qinvokable]
        fn set_watchdog(self: Pin<&mut VmDetails>, uri: &QString, model: &QString, action: &QString);

        #[qinvokable]
        fn apply_memballoon(self: Pin<&mut VmDetails>, uri: &QString, model: &QString);

        #[qinvokable]
        fn set_smartcard(self: Pin<&mut VmDetails>, uri: &QString, mode: &QString);

        #[qinvokable]
        fn set_panic(self: Pin<&mut VmDetails>, uri: &QString, model: &QString);

        // --- CPU Pinning ---

        /// `pinning` is a semicolon-separated list of "vcpu:cpuset" pairs
        /// e.g. "0:0-1;1:2-3". `emulatorpin` is the cpuset for the emulator
        /// thread, or empty for none.
        #[qinvokable]
        fn set_cpu_pinning(self: Pin<&mut VmDetails>, uri: &QString, pinning: &QString, emulatorpin: &QString);

        // --- Filesystems ---

        #[qinvokable]
        fn add_filesystem(self: Pin<&mut VmDetails>, uri: &QString, driver: &QString, source: &QString, target: &QString);

        #[qinvokable]
        fn remove_filesystem(self: Pin<&mut VmDetails>, uri: &QString, target: &QString);

        // --- Serial / Console ---

        #[qinvokable]
        fn add_serial(self: Pin<&mut VmDetails>, uri: &QString, is_console: bool, target_type: &QString);

        #[qinvokable]
        fn remove_serial(self: Pin<&mut VmDetails>, uri: &QString, is_console: bool, port: u32);

        // --- Channels ---

        #[qinvokable]
        fn add_channel(self: Pin<&mut VmDetails>, uri: &QString, channel_type: &QString, target_name: &QString);

        #[qinvokable]
        fn remove_channel(self: Pin<&mut VmDetails>, uri: &QString, target_name: &QString);

        // --- Input Devices ---

        #[qinvokable]
        fn add_input(self: Pin<&mut VmDetails>, uri: &QString, input_type: &QString, bus: &QString);

        #[qinvokable]
        fn remove_input(self: Pin<&mut VmDetails>, uri: &QString, input_type: &QString, bus: &QString);

        // --- Controllers ---

        #[qinvokable]
        fn add_controller(self: Pin<&mut VmDetails>, uri: &QString, controller_type: &QString, model: &QString);

        #[qinvokable]
        fn remove_controller(self: Pin<&mut VmDetails>, uri: &QString, controller_type: &QString, index: u32);

        // --- Host device removal ---

        #[qinvokable]
        fn remove_hostdev(self: Pin<&mut VmDetails>, uri: &QString, address_key: &QString);

        // --- CD-ROM media ---

        #[qinvokable]
        fn eject_cdrom(self: Pin<&mut VmDetails>, uri: &QString, target_dev: &QString);

        #[qinvokable]
        fn change_cdrom_media(self: Pin<&mut VmDetails>, uri: &QString, target_dev: &QString, iso_path: &QString);
    }
}

use core::pin::Pin;

use cxx_qt_lib::{QList, QString, QStringList};
use krustyvman_backend::{
    domain::{create_disk_image, get_domain_xml, update_domain_xml},
    domain_xml::{
        add_channel_device, add_controller, add_disk_device, add_filesystem, add_hostdev_device,
        add_input_device, add_network_device, add_serial_device,
        change_cdrom_media as xml_change_cdrom_media,
        change_network_source as xml_change_network_source, eject_cdrom as xml_eject_cdrom,
        modify_boot_order, modify_cpu_model, modify_cputune, modify_domain_xml, modify_firmware,
        modify_graphics, modify_memballoon, modify_panic, modify_rng, modify_smartcard,
        modify_sound, modify_tpm, modify_video, modify_watchdog, parse_domain_xml,
        remove_channel_device, remove_controller, remove_disk_device, remove_filesystem,
        remove_hostdev_device, remove_input_device, remove_network_device, remove_serial_device,
    },
    types::{
        BootDevice, ChangeNetworkSourceParams, ChannelInfo, ControllerInfo, CpuMode, CpuTune,
        FilesystemInfo, FirmwareType, GraphicsType, HostdevInfo, InputInfo, MemballoonModel,
        NetworkSourceType, NewDiskParams, NewNetworkParams, PanicModel, RngBackend, SerialInfo,
        SmartcardMode, SoundModel, TpmModel, VcpuPin, VideoModel, WatchdogAction, WatchdogModel,
    },
};

/// Parse the address_key format produced by `HostdevInfo::address_key`
/// back into a HostdevInfo. Returns None if the key is malformed.
fn hostdev_from_key(key: &str, display_name: &str) -> Option<HostdevInfo> {
    if let Some(rest) = key.strip_prefix("pci:") {
        let parts: Vec<&str> = rest.split(':').collect();
        if parts.len() != 4 {
            return None;
        }
        Some(HostdevInfo {
            device_type: "pci".to_string(),
            pci_domain: Some(parts[0].to_string()),
            pci_bus: Some(parts[1].to_string()),
            pci_slot: Some(parts[2].to_string()),
            pci_function: Some(parts[3].to_string()),
            usb_vendor: None,
            usb_product: None,
            display_name: display_name.to_string(),
        })
    } else if let Some(rest) = key.strip_prefix("usb:") {
        let parts: Vec<&str> = rest.split(':').collect();
        if parts.len() != 2 {
            return None;
        }
        Some(HostdevInfo {
            device_type: "usb".to_string(),
            pci_domain: None,
            pci_bus: None,
            pci_slot: None,
            pci_function: None,
            usb_vendor: Some(parts[0].to_string()),
            usb_product: Some(parts[1].to_string()),
            display_name: display_name.to_string(),
        })
    } else {
        None
    }
}

fn to_qstringlist<I: IntoIterator<Item = String>>(iter: I) -> QStringList {
    let mut list: QList<QString> = QList::default();
    for s in iter {
        list.append(QString::from(&s));
    }
    QStringList::from(&list)
}

pub struct VmDetailsRust {
    name: QString,
    uuid: QString,
    os_type: QString,
    arch: QString,
    firmware: QString,
    cpu_mode: QString,
    cpu_model: QString,
    vcpus: u32,
    memory_kib: u64,
    last_error: QString,
    loaded: bool,
    disk_targets: QStringList,
    disk_sources: QStringList,
    disk_buses: QStringList,
    disk_types: QStringList,
    net_macs: QStringList,
    net_types: QStringList,
    net_sources: QStringList,
    net_models: QStringList,
    raw_xml: QString,
    os_name: QString,
    boot_order: QStringList,
    graphics_type: QString,
    graphics_port: QString,
    graphics_listen: QString,
    video_model: QString,
    video_details: QString,
    sound_model: QString,
    tpm_model: QString,
    tpm_version: QString,
    fs_sources: QStringList,
    fs_targets: QStringList,
    fs_drivers: QStringList,
    pin_vcpus: QStringList,
    pin_cpusets: QStringList,
    emulatorpin: QString,
    hostdev_names: QStringList,
    hostdev_types: QStringList,
    serial_names: QStringList,
    serial_details: QStringList,
    channel_names: QStringList,
    channel_details: QStringList,
    input_names: QStringList,
    controller_names: QStringList,
    rng_backend: QString,
    watchdog_model: QString,
    watchdog_action: QString,
    memballoon: QString,
}

impl Default for VmDetailsRust {
    fn default() -> Self {
        Self {
            name: QString::default(),
            uuid: QString::default(),
            os_type: QString::default(),
            arch: QString::default(),
            firmware: QString::default(),
            cpu_mode: QString::default(),
            cpu_model: QString::default(),
            vcpus: 0,
            memory_kib: 0,
            last_error: QString::default(),
            loaded: false,
            disk_targets: QStringList::default(),
            disk_sources: QStringList::default(),
            disk_buses: QStringList::default(),
            disk_types: QStringList::default(),
            net_macs: QStringList::default(),
            net_types: QStringList::default(),
            net_sources: QStringList::default(),
            net_models: QStringList::default(),
            raw_xml: QString::default(),
            os_name: QString::default(),
            boot_order: QStringList::default(),
            graphics_type: QString::default(),
            graphics_port: QString::default(),
            graphics_listen: QString::default(),
            video_model: QString::default(),
            video_details: QString::default(),
            sound_model: QString::default(),
            tpm_model: QString::default(),
            tpm_version: QString::default(),
            fs_sources: QStringList::default(),
            fs_targets: QStringList::default(),
            fs_drivers: QStringList::default(),
            pin_vcpus: QStringList::default(),
            pin_cpusets: QStringList::default(),
            emulatorpin: QString::default(),
            hostdev_names: QStringList::default(),
            hostdev_types: QStringList::default(),
            serial_names: QStringList::default(),
            serial_details: QStringList::default(),
            channel_names: QStringList::default(),
            channel_details: QStringList::default(),
            input_names: QStringList::default(),
            controller_names: QStringList::default(),
            rng_backend: QString::default(),
            watchdog_model: QString::default(),
            watchdog_action: QString::default(),
            memballoon: QString::default(),
        }
    }
}

impl qobject::VmDetails {
    /// Fetch + parse the domain XML for `uuid` on `uri` and fan the
    /// results out to the individual Q_PROPERTYs. On failure every field
    /// is left at its prior value and `lastError` is set.
    pub fn load_from_uuid(mut self: Pin<&mut Self>, uri: &QString, uuid: &QString) {
        let uri_s = uri.to_string();
        let uuid_s = uuid.to_string();
        log::debug!("VmDetails::load_from_uuid uri={uri_s} uuid={uuid_s}");

        let xml = match get_domain_xml(&uri_s, &uuid_s) {
            Ok(x) => x,
            Err(e) => {
                let msg = format!("get_domain_xml: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
                return;
            }
        };

        let details = match parse_domain_xml(&xml) {
            Ok(d) => d,
            Err(e) => {
                let msg = format!("parse_domain_xml: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
                return;
            }
        };

        self.as_mut().set_name(QString::from(&details.name));
        self.as_mut().set_uuid(QString::from(&details.uuid));
        self.as_mut().set_os_type(QString::from(&details.os_type));
        self.as_mut().set_arch(QString::from(&details.arch));
        self.as_mut().set_firmware(QString::from(&details.firmware.to_string()));
        self.as_mut().set_cpu_mode(QString::from(&details.cpu_mode.to_string()));
        self.as_mut()
            .set_cpu_model(QString::from(details.cpu_model.as_deref().unwrap_or("")));
        self.as_mut().set_vcpus(details.vcpus);
        self.as_mut().set_memory_kib(details.memory_kib);

        self.as_mut()
            .set_disk_targets(to_qstringlist(details.disks.iter().map(|d| d.target_dev.clone())));
        self.as_mut().set_disk_sources(to_qstringlist(
            details
                .disks
                .iter()
                .map(|d| d.source_file.clone().unwrap_or_default()),
        ));
        self.as_mut()
            .set_disk_buses(to_qstringlist(details.disks.iter().map(|d| d.bus.clone())));
        self.as_mut()
            .set_disk_types(to_qstringlist(details.disks.iter().map(|d| d.device_type.clone())));

        self.as_mut().set_net_macs(to_qstringlist(
            details
                .networks
                .iter()
                .map(|n| n.mac_address.clone().unwrap_or_default()),
        ));
        self.as_mut().set_net_types(to_qstringlist(
            details.networks.iter().map(|n| n.interface_type.clone()),
        ));
        self.as_mut()
            .set_net_sources(to_qstringlist(details.networks.iter().map(|n| n.display_source())));
        self.as_mut().set_net_models(to_qstringlist(
            details
                .networks
                .iter()
                .map(|n| n.model_type.clone().unwrap_or_default()),
        ));

        // OS name
        self.as_mut().set_os_name(QString::from(
            details.os_name.as_deref().unwrap_or(""),
        ));

        // Boot order
        self.as_mut().set_boot_order(to_qstringlist(
            details.boot_order.iter().map(|b| b.label().to_string()),
        ));

        // Graphics
        if let Some(ref gfx) = details.graphics {
            self.as_mut()
                .set_graphics_type(QString::from(gfx.graphics_type.label()));
            self.as_mut().set_graphics_port(QString::from(
                &gfx.port.map(|p| p.to_string()).unwrap_or_default(),
            ));
            self.as_mut().set_graphics_listen(QString::from(
                gfx.listen_address.as_deref().unwrap_or(""),
            ));
        } else {
            self.as_mut().set_graphics_type(QString::default());
            self.as_mut().set_graphics_port(QString::default());
            self.as_mut().set_graphics_listen(QString::default());
        }

        // Video
        if let Some(ref vid) = details.video {
            self.as_mut()
                .set_video_model(QString::from(vid.model.label()));
            let mut parts = Vec::new();
            if let Some(vram) = vid.vram {
                parts.push(format!("{} KiB VRAM", vram));
            }
            if let Some(heads) = vid.heads {
                parts.push(format!("{} head(s)", heads));
            }
            if vid.accel3d {
                parts.push("3D accel".to_string());
            }
            self.as_mut()
                .set_video_details(QString::from(&parts.join(", ")));
        } else {
            self.as_mut().set_video_model(QString::default());
            self.as_mut().set_video_details(QString::default());
        }

        // Sound
        if let Some(ref snd) = details.sound {
            self.as_mut()
                .set_sound_model(QString::from(snd.model.label()));
        } else {
            self.as_mut().set_sound_model(QString::default());
        }

        // TPM
        if let Some(ref tpm) = details.tpm {
            self.as_mut()
                .set_tpm_model(QString::from(tpm.model.label()));
            self.as_mut()
                .set_tpm_version(QString::from(&tpm.version));
        } else {
            self.as_mut().set_tpm_model(QString::default());
            self.as_mut().set_tpm_version(QString::default());
        }

        // Filesystems
        self.as_mut().set_fs_sources(to_qstringlist(
            details.filesystems.iter().map(|f| f.source_dir.clone()),
        ));
        self.as_mut().set_fs_targets(to_qstringlist(
            details.filesystems.iter().map(|f| f.target_dir.clone()),
        ));
        self.as_mut().set_fs_drivers(to_qstringlist(
            details.filesystems.iter().map(|f| f.driver.clone()),
        ));

        // CPU pinning
        self.as_mut().set_pin_vcpus(to_qstringlist(
            details
                .cpu_tune
                .vcpu_pins
                .iter()
                .map(|p| p.vcpu.to_string()),
        ));
        self.as_mut().set_pin_cpusets(to_qstringlist(
            details
                .cpu_tune
                .vcpu_pins
                .iter()
                .map(|p| p.cpuset.clone()),
        ));
        self.as_mut().set_emulatorpin(QString::from(
            details.cpu_tune.emulatorpin.as_deref().unwrap_or(""),
        ));

        // Host devices
        self.as_mut().set_hostdev_names(to_qstringlist(
            details.hostdevs.iter().map(|h| h.display_name.clone()),
        ));
        self.as_mut().set_hostdev_types(to_qstringlist(
            details.hostdevs.iter().map(|h| h.device_type.clone()),
        ));

        // Serials / consoles
        self.as_mut().set_serial_names(to_qstringlist(
            details.serials.iter().map(|s| s.display_name()),
        ));
        self.as_mut().set_serial_details(to_qstringlist(
            details.serials.iter().map(|s| s.display_subtitle()),
        ));

        // Channels
        self.as_mut().set_channel_names(to_qstringlist(
            details.channels.iter().map(|c| c.display_name()),
        ));
        self.as_mut().set_channel_details(to_qstringlist(
            details.channels.iter().map(|c| c.display_subtitle()),
        ));

        // Input devices
        self.as_mut().set_input_names(to_qstringlist(
            details.inputs.iter().map(|i| i.display_name()),
        ));

        // Controllers
        self.as_mut().set_controller_names(to_qstringlist(
            details.controllers.iter().map(|c| c.display_name()),
        ));

        // RNG
        self.as_mut().set_rng_backend(QString::from(
            details
                .rng
                .as_ref()
                .map(|r| r.label())
                .unwrap_or(""),
        ));

        // Watchdog
        if let Some(ref wd) = details.watchdog {
            self.as_mut()
                .set_watchdog_model(QString::from(wd.model.label()));
            self.as_mut()
                .set_watchdog_action(QString::from(wd.action.label()));
        } else {
            self.as_mut().set_watchdog_model(QString::default());
            self.as_mut().set_watchdog_action(QString::default());
        }

        // Memballoon
        self.as_mut().set_memballoon(QString::from(
            details
                .memballoon
                .as_ref()
                .map(|m| m.as_str())
                .unwrap_or(""),
        ));

        self.as_mut().set_last_error(QString::default());
        self.as_mut().set_loaded(true);
        log::debug!(
            "VmDetails::load_from_uuid ok name={} disks={} nics={}",
            details.name,
            details.disks.len(),
            details.networks.len()
        );
    }

    /// Fetch the live domain XML from libvirt into `raw_xml` so QML's
    /// editor can bind to it. On failure `last_error` is set and
    /// `raw_xml` is left unchanged.
    pub fn load_xml(mut self: Pin<&mut Self>, uri: &QString, uuid: &QString) {
        let uri_s = uri.to_string();
        let uuid_s = uuid.to_string();
        log::debug!("VmDetails::load_xml uri={uri_s} uuid={uuid_s}");
        match get_domain_xml(&uri_s, &uuid_s) {
            Ok(xml) => {
                self.as_mut().set_raw_xml(QString::from(&xml));
                self.as_mut().set_last_error(QString::default());
            }
            Err(e) => {
                let msg = format!("get_domain_xml: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
            }
        }
    }

    /// Redefine the domain from edited XML. On success the parsed
    /// details are refreshed so the summary page reflects any renames
    /// or config changes.
    pub fn save_xml(mut self: Pin<&mut Self>, uri: &QString, xml: &QString) {
        let uri_s = uri.to_string();
        let xml_s = xml.to_string();
        log::info!("VmDetails::save_xml uri={uri_s} bytes={}", xml_s.len());
        match update_domain_xml(&uri_s, &xml_s) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
                // Refresh the parsed details from the new XML.
                let uuid = self.as_ref().uuid().clone();
                self.load_from_uuid(uri, &uuid);
            }
            Err(e) => {
                let msg = format!("update_domain_xml: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
            }
        }
    }

    #[allow(clippy::too_many_arguments)]
    pub fn add_disk(
        mut self: Pin<&mut Self>,
        uri: &QString,
        source_file: &QString,
        target_dev: &QString,
        bus: &QString,
        device_type: &QString,
        driver_type: &QString,
        create_new: bool,
        size_gib: u64,
    ) {
        let uri_s = uri.to_string();
        let source = source_file.to_string();
        let uuid = self.as_ref().uuid().clone();
        let uuid_s = uuid.to_string();
        log::info!("VmDetails::add_disk uuid={uuid_s} source={source} create_new={create_new}");

        if uuid_s.is_empty() {
            self.as_mut()
                .set_last_error(QString::from("add_disk: no VM loaded"));
            return;
        }

        if create_new {
            if let Err(e) = create_disk_image(&source, size_gib) {
                let msg = format!("create_disk_image: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
                return;
            }
        }

        let xml = match get_domain_xml(&uri_s, &uuid_s) {
            Ok(x) => x,
            Err(e) => {
                let msg = format!("get_domain_xml: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
                return;
            }
        };

        let params = NewDiskParams {
            source_file: source,
            target_dev: target_dev.to_string(),
            bus: bus.to_string(),
            device_type: device_type.to_string(),
            driver_type: driver_type.to_string(),
            create_new,
            size_gib,
        };

        let new_xml = match add_disk_device(&xml, &params) {
            Ok(x) => x,
            Err(e) => {
                let msg = format!("add_disk_device: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
                return;
            }
        };

        match update_domain_xml(&uri_s, &new_xml) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
                self.load_from_uuid(uri, &uuid);
            }
            Err(e) => {
                let msg = format!("update_domain_xml: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
            }
        }
    }

    pub fn remove_disk(mut self: Pin<&mut Self>, uri: &QString, target_dev: &QString) {
        let uri_s = uri.to_string();
        let target = target_dev.to_string();
        let uuid = self.as_ref().uuid().clone();
        let uuid_s = uuid.to_string();
        log::info!("VmDetails::remove_disk uuid={uuid_s} target={target}");

        if uuid_s.is_empty() {
            self.as_mut()
                .set_last_error(QString::from("remove_disk: no VM loaded"));
            return;
        }

        let xml = match get_domain_xml(&uri_s, &uuid_s) {
            Ok(x) => x,
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("get_domain_xml: {e}")));
                return;
            }
        };

        let new_xml = match remove_disk_device(&xml, &target) {
            Ok(x) => x,
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("remove_disk_device: {e}")));
                return;
            }
        };

        match update_domain_xml(&uri_s, &new_xml) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
                self.load_from_uuid(uri, &uuid);
            }
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("update_domain_xml: {e}")));
            }
        }
    }

    pub fn add_network(
        mut self: Pin<&mut Self>,
        uri: &QString,
        source_network: &QString,
        model_type: &QString,
        mac_address: &QString,
    ) {
        let uri_s = uri.to_string();
        let uuid = self.as_ref().uuid().clone();
        let uuid_s = uuid.to_string();
        log::info!(
            "VmDetails::add_network uuid={uuid_s} source={} model={}",
            source_network.to_string(),
            model_type.to_string()
        );

        if uuid_s.is_empty() {
            self.as_mut()
                .set_last_error(QString::from("add_network: no VM loaded"));
            return;
        }

        let xml = match get_domain_xml(&uri_s, &uuid_s) {
            Ok(x) => x,
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("get_domain_xml: {e}")));
                return;
            }
        };

        let mac = mac_address.to_string();
        let params = NewNetworkParams {
            source_network: source_network.to_string(),
            model_type: model_type.to_string(),
            mac_address: if mac.is_empty() { None } else { Some(mac) },
        };

        let new_xml = match add_network_device(&xml, &params) {
            Ok(x) => x,
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("add_network_device: {e}")));
                return;
            }
        };

        match update_domain_xml(&uri_s, &new_xml) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
                self.load_from_uuid(uri, &uuid);
            }
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("update_domain_xml: {e}")));
            }
        }
    }

    pub fn remove_network(mut self: Pin<&mut Self>, uri: &QString, mac_address: &QString) {
        let uri_s = uri.to_string();
        let mac = mac_address.to_string();
        let uuid = self.as_ref().uuid().clone();
        let uuid_s = uuid.to_string();
        log::info!("VmDetails::remove_network uuid={uuid_s} mac={mac}");

        if uuid_s.is_empty() {
            self.as_mut()
                .set_last_error(QString::from("remove_network: no VM loaded"));
            return;
        }

        let xml = match get_domain_xml(&uri_s, &uuid_s) {
            Ok(x) => x,
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("get_domain_xml: {e}")));
                return;
            }
        };

        let new_xml = match remove_network_device(&xml, &mac) {
            Ok(x) => x,
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("remove_network_device: {e}")));
                return;
            }
        };

        match update_domain_xml(&uri_s, &new_xml) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
                self.load_from_uuid(uri, &uuid);
            }
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("update_domain_xml: {e}")));
            }
        }
    }

    pub fn change_network_source(
        mut self: Pin<&mut Self>,
        uri: &QString,
        mac_address: &QString,
        source_type: &QString,
        source_value: &QString,
    ) {
        let uri_s = uri.to_string();
        let mac = mac_address.to_string();
        let uuid = self.as_ref().uuid().clone();
        let uuid_s = uuid.to_string();
        log::info!(
            "VmDetails::change_network_source uuid={uuid_s} mac={mac} type={} value={}",
            source_type.to_string(),
            source_value.to_string()
        );

        if uuid_s.is_empty() {
            self.as_mut()
                .set_last_error(QString::from("change_network_source: no VM loaded"));
            return;
        }

        let source_type_enum = match source_type.to_string().as_str() {
            "bridge" => NetworkSourceType::Bridge,
            "macvtap" => NetworkSourceType::Macvtap,
            "vdpa" => NetworkSourceType::Vdpa,
            _ => NetworkSourceType::VirtualNetwork,
        };
        let params = ChangeNetworkSourceParams {
            source_type: source_type_enum,
            value: source_value.to_string(),
        };

        let xml = match get_domain_xml(&uri_s, &uuid_s) {
            Ok(x) => x,
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("get_domain_xml: {e}")));
                return;
            }
        };

        let new_xml = match xml_change_network_source(&xml, &mac, &params) {
            Ok(x) => x,
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("change_network_source: {e}")));
                return;
            }
        };

        match update_domain_xml(&uri_s, &new_xml) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
                self.load_from_uuid(uri, &uuid);
            }
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("update_domain_xml: {e}")));
            }
        }
    }

    pub fn add_hostdev(
        mut self: Pin<&mut Self>,
        uri: &QString,
        address_key: &QString,
        display_name: &QString,
    ) {
        let uri_s = uri.to_string();
        let key_s = address_key.to_string();
        let name_s = display_name.to_string();
        let uuid = self.as_ref().uuid().clone();
        let uuid_s = uuid.to_string();
        log::info!("VmDetails::add_hostdev uuid={uuid_s} key={key_s}");

        if uuid_s.is_empty() {
            self.as_mut()
                .set_last_error(QString::from("add_hostdev: no VM loaded"));
            return;
        }

        let Some(info) = hostdev_from_key(&key_s, &name_s) else {
            self.as_mut()
                .set_last_error(QString::from(&format!(
                    "add_hostdev: unrecognised address key {key_s}"
                )));
            return;
        };

        let xml = match get_domain_xml(&uri_s, &uuid_s) {
            Ok(x) => x,
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("get_domain_xml: {e}")));
                return;
            }
        };

        let new_xml = match add_hostdev_device(&xml, &info) {
            Ok(x) => x,
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("add_hostdev_device: {e}")));
                return;
            }
        };

        match update_domain_xml(&uri_s, &new_xml) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
                self.load_from_uuid(uri, &uuid);
            }
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("update_domain_xml: {e}")));
            }
        }
    }

    pub fn apply_config(
        mut self: Pin<&mut Self>,
        uri: &QString,
        vcpus: u32,
        memory_mib: u64,
        cpu_mode: &QString,
        cpu_model: &QString,
    ) {
        let uri_s = uri.to_string();
        let uuid = self.as_ref().uuid().clone();
        let uuid_s = uuid.to_string();
        log::info!(
            "VmDetails::apply_config uuid={uuid_s} vcpus={vcpus} mem_mib={memory_mib} cpu_mode={}",
            cpu_mode.to_string()
        );

        if uuid_s.is_empty() {
            self.as_mut()
                .set_last_error(QString::from("apply_config: no VM loaded"));
            return;
        }

        let xml = match get_domain_xml(&uri_s, &uuid_s) {
            Ok(x) => x,
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("get_domain_xml: {e}")));
                return;
            }
        };

        let xml = if vcpus > 0 && memory_mib > 0 {
            match modify_domain_xml(&xml, vcpus, memory_mib) {
                Ok(x) => x,
                Err(e) => {
                    self.as_mut()
                        .set_last_error(QString::from(&format!("modify_domain_xml: {e}")));
                    return;
                }
            }
        } else {
            xml
        };

        let mode_s = cpu_mode.to_string();
        let mode = CpuMode::from_str(&mode_s);
        let model_s = cpu_model.to_string();
        let model_opt = if model_s.is_empty() { None } else { Some(model_s.as_str()) };

        let new_xml = match modify_cpu_model(&xml, mode, model_opt) {
            Ok(x) => x,
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("modify_cpu_model: {e}")));
                return;
            }
        };

        match update_domain_xml(&uri_s, &new_xml) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
                self.load_from_uuid(uri, &uuid);
            }
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("update_domain_xml: {e}")));
            }
        }
    }

    // --- Helper: fetch XML, apply a transform, save, reload ---

    fn xml_modify<F>(mut self: Pin<&mut Self>, uri: &QString, label: &str, f: F)
    where
        F: FnOnce(&str) -> Result<String, krustyvman_backend::error::AppError>,
    {
        let uri_s = uri.to_string();
        let uuid = self.as_ref().uuid().clone();
        let uuid_s = uuid.to_string();
        log::info!("VmDetails::{label} uuid={uuid_s}");

        if uuid_s.is_empty() {
            self.as_mut()
                .set_last_error(QString::from(&format!("{label}: no VM loaded")));
            return;
        }

        let xml = match get_domain_xml(&uri_s, &uuid_s) {
            Ok(x) => x,
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("get_domain_xml: {e}")));
                return;
            }
        };

        let new_xml = match f(&xml) {
            Ok(x) => x,
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("{label}: {e}")));
                return;
            }
        };

        match update_domain_xml(&uri_s, &new_xml) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
                self.load_from_uuid(uri, &uuid);
            }
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("update_domain_xml: {e}")));
            }
        }
    }

    // --- Display & Media ---

    pub fn set_graphics(self: Pin<&mut Self>, uri: &QString, graphics_type: &QString) {
        let gt = GraphicsType::from_str(&graphics_type.to_string());
        self.xml_modify(uri, "set_graphics", |xml| modify_graphics(xml, gt));
    }

    pub fn set_video(self: Pin<&mut Self>, uri: &QString, model: &QString, accel3d: bool) {
        let vm = VideoModel::from_str(&model.to_string());
        self.xml_modify(uri, "set_video", |xml| modify_video(xml, vm, accel3d));
    }

    pub fn set_sound(self: Pin<&mut Self>, uri: &QString, model: &QString) {
        let sm = SoundModel::from_str(&model.to_string());
        self.xml_modify(uri, "set_sound", |xml| modify_sound(xml, sm));
    }

    // --- Boot & Firmware ---

    pub fn apply_boot_order(self: Pin<&mut Self>, uri: &QString, devices: &QString) {
        let devs: Vec<BootDevice> = devices
            .to_string()
            .split(',')
            .filter_map(|s| BootDevice::from_str(s.trim()))
            .collect();
        self.xml_modify(uri, "set_boot_order", |xml| modify_boot_order(xml, &devs));
    }

    pub fn apply_firmware(self: Pin<&mut Self>, uri: &QString, firmware: &QString) {
        let fw = FirmwareType::from_str(&firmware.to_string());
        self.xml_modify(uri, "set_firmware", |xml| modify_firmware(xml, fw));
    }

    // --- Security & Misc Devices ---

    pub fn set_tpm(self: Pin<&mut Self>, uri: &QString, model: &QString) {
        let tm = TpmModel::from_str(&model.to_string());
        self.xml_modify(uri, "set_tpm", |xml| modify_tpm(xml, tm));
    }

    pub fn set_rng(self: Pin<&mut Self>, uri: &QString, backend: &QString) {
        let b = backend.to_string();
        let rng = if b.is_empty() || b == "none" {
            None
        } else {
            RngBackend::from_path(&b)
        };
        self.xml_modify(uri, "set_rng", |xml| modify_rng(xml, rng));
    }

    pub fn set_watchdog(self: Pin<&mut Self>, uri: &QString, model: &QString, action: &QString) {
        let wm = WatchdogModel::from_str(&model.to_string());
        let wa = WatchdogAction::from_str(&action.to_string());
        self.xml_modify(uri, "set_watchdog", |xml| modify_watchdog(xml, wm, wa));
    }

    pub fn apply_memballoon(self: Pin<&mut Self>, uri: &QString, model: &QString) {
        let mm = MemballoonModel::from_str(&model.to_string());
        self.xml_modify(uri, "set_memballoon", |xml| modify_memballoon(xml, mm));
    }

    pub fn set_smartcard(self: Pin<&mut Self>, uri: &QString, mode: &QString) {
        let sm = SmartcardMode::from_str(&mode.to_string());
        self.xml_modify(uri, "set_smartcard", |xml| modify_smartcard(xml, sm));
    }

    pub fn set_panic(self: Pin<&mut Self>, uri: &QString, model: &QString) {
        let pm = PanicModel::from_str(&model.to_string());
        self.xml_modify(uri, "set_panic", |xml| modify_panic(xml, pm));
    }

    // --- CPU Pinning ---

    pub fn set_cpu_pinning(self: Pin<&mut Self>, uri: &QString, pinning: &QString, emulatorpin_qs: &QString) {
        let pin_s = pinning.to_string();
        let emu_s = emulatorpin_qs.to_string();
        let vcpu_pins: Vec<VcpuPin> = pin_s
            .split(';')
            .filter(|s| !s.is_empty())
            .filter_map(|pair| {
                let mut parts = pair.splitn(2, ':');
                let vcpu = parts.next()?.parse().ok()?;
                let cpuset = parts.next()?.to_string();
                Some(VcpuPin { vcpu, cpuset })
            })
            .collect();
        let tune = CpuTune {
            vcpu_pins,
            emulatorpin: if emu_s.is_empty() { None } else { Some(emu_s) },
        };
        self.xml_modify(uri, "set_cpu_pinning", |xml| modify_cputune(xml, &tune));
    }

    // --- Filesystems ---

    pub fn add_filesystem(self: Pin<&mut Self>, uri: &QString, driver: &QString, source: &QString, target: &QString) {
        let info = FilesystemInfo {
            driver: driver.to_string(),
            source_dir: source.to_string(),
            target_dir: target.to_string(),
            accessmode: None,
        };
        self.xml_modify(uri, "add_filesystem", |xml| add_filesystem(xml, &info));
    }

    pub fn remove_filesystem(self: Pin<&mut Self>, uri: &QString, target: &QString) {
        let t = target.to_string();
        self.xml_modify(uri, "remove_filesystem", |xml| remove_filesystem(xml, &t));
    }

    // --- Serial / Console ---

    pub fn add_serial(self: Pin<&mut Self>, uri: &QString, is_console: bool, target_type: &QString) {
        let info = SerialInfo {
            is_console,
            target_type: target_type.to_string(),
            port: 0, // backend assigns next available
        };
        self.xml_modify(uri, "add_serial", |xml| add_serial_device(xml, &info));
    }

    pub fn remove_serial(self: Pin<&mut Self>, uri: &QString, is_console: bool, port: u32) {
        let info = SerialInfo {
            is_console,
            target_type: String::new(),
            port,
        };
        self.xml_modify(uri, "remove_serial", |xml| remove_serial_device(xml, &info));
    }

    // --- Channels ---

    pub fn add_channel(self: Pin<&mut Self>, uri: &QString, channel_type: &QString, target_name: &QString) {
        let info = ChannelInfo {
            channel_type: channel_type.to_string(),
            target_name: target_name.to_string(),
        };
        self.xml_modify(uri, "add_channel", |xml| add_channel_device(xml, &info));
    }

    pub fn remove_channel(self: Pin<&mut Self>, uri: &QString, target_name: &QString) {
        let t = target_name.to_string();
        self.xml_modify(uri, "remove_channel", |xml| remove_channel_device(xml, &t));
    }

    // --- Input Devices ---

    pub fn add_input(self: Pin<&mut Self>, uri: &QString, input_type: &QString, bus: &QString) {
        let info = InputInfo {
            input_type: input_type.to_string(),
            bus: bus.to_string(),
        };
        self.xml_modify(uri, "add_input", |xml| add_input_device(xml, &info));
    }

    pub fn remove_input(self: Pin<&mut Self>, uri: &QString, input_type: &QString, bus: &QString) {
        let info = InputInfo {
            input_type: input_type.to_string(),
            bus: bus.to_string(),
        };
        self.xml_modify(uri, "remove_input", |xml| remove_input_device(xml, &info));
    }

    // --- Controllers ---

    pub fn add_controller(self: Pin<&mut Self>, uri: &QString, controller_type: &QString, model: &QString) {
        let m = model.to_string();
        let info = ControllerInfo {
            controller_type: controller_type.to_string(),
            model: if m.is_empty() { None } else { Some(m) },
            index: 0, // backend assigns next available
        };
        self.xml_modify(uri, "add_controller", |xml| add_controller(xml, &info));
    }

    pub fn remove_controller(self: Pin<&mut Self>, uri: &QString, controller_type: &QString, index: u32) {
        let info = ControllerInfo {
            controller_type: controller_type.to_string(),
            model: None,
            index,
        };
        self.xml_modify(uri, "remove_controller", |xml| remove_controller(xml, &info));
    }

    // --- Host device removal ---

    pub fn remove_hostdev(mut self: Pin<&mut Self>, uri: &QString, address_key: &QString) {
        let key_s = address_key.to_string();
        let Some(info) = hostdev_from_key(&key_s, "") else {
            self.as_mut()
                .set_last_error(QString::from(&format!(
                    "remove_hostdev: unrecognised address key {key_s}"
                )));
            return;
        };
        self.xml_modify(uri, "remove_hostdev", |xml| remove_hostdev_device(xml, &info));
    }

    // --- CD-ROM media ---

    pub fn eject_cdrom(self: Pin<&mut Self>, uri: &QString, target_dev: &QString) {
        let t = target_dev.to_string();
        self.xml_modify(uri, "eject_cdrom", |xml| xml_eject_cdrom(xml, &t));
    }

    pub fn change_cdrom_media(self: Pin<&mut Self>, uri: &QString, target_dev: &QString, iso_path: &QString) {
        let t = target_dev.to_string();
        let p = iso_path.to_string();
        self.xml_modify(uri, "change_cdrom_media", |xml| {
            xml_change_cdrom_media(xml, &t, &p)
        });
    }

    /// Reset to empty state. Called by QML when navigating away from the
    /// details page so a subsequent load shows a clean slate.
    pub fn clear(mut self: Pin<&mut Self>) {
        self.as_mut().set_name(QString::default());
        self.as_mut().set_uuid(QString::default());
        self.as_mut().set_loaded(false);
        self.as_mut().set_last_error(QString::default());
    }
}
