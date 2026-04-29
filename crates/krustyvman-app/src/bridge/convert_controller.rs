// Phase 2 slice: ConvertController bridge — VMware + VirtualBox import.
//
// A single QML singleton that handles both source formats. The QML flow
// is:
//   1. User picks a file (.vmx / .ovf / .ova / .vbox).
//   2. `ConvertController.scan(path)` parses it, populates parallel
//      QStringLists describing the detected config, and flips
//      `sourceKind` to "vmware" | "virtualbox".
//   3. User picks target pool + name + disk format + a single NIC
//      source that will be applied uniformly to every detected NIC
//      (per-NIC mapping can be added later).
//   4. `ConvertController.convert(...)` runs the backend converter on
//      a worker thread. Progress is marshalled back via `qt_thread`.
//
// On success the AppController should refresh its list; QML does that
// by observing `running` transition and a non-empty `lastResult`.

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
        #[qproperty(QString, source_kind)]
        #[qproperty(QString, source_path)]
        #[qproperty(QString, detected_name)]
        #[qproperty(u32, vcpus)]
        #[qproperty(u64, memory_mib)]
        #[qproperty(QString, firmware)]
        #[qproperty(QString, guest_os)]
        #[qproperty(QStringList, disk_paths)]
        #[qproperty(QStringList, disk_buses)]
        #[qproperty(QStringList, nic_macs)]
        #[qproperty(QStringList, nic_types)]
        #[qproperty(QStringList, nic_adapters)]
        #[qproperty(bool, running)]
        #[qproperty(f64, progress)]
        #[qproperty(QString, status_message)]
        #[qproperty(QString, last_error)]
        #[qproperty(QString, last_result)]
        type ConvertController = super::ConvertControllerRust;

        /// Parse a .vmx / .ovf / .ova / .vbox file and populate the
        /// detected-config properties. Errors go to `lastError`.
        #[qinvokable]
        fn scan(self: Pin<&mut ConvertController>, path: &QString);

        /// Forget any scanned config.
        #[qinvokable]
        fn clear(self: Pin<&mut ConvertController>);

        /// Start the conversion. `nic_source_type` is one of
        /// "network" / "bridge" / "macvtap" / "vdpa" and is applied to
        /// every detected NIC (preserving the original MAC). No-op if
        /// no scan has been performed or another conversion is running.
        #[qinvokable]
        fn convert(
            self: Pin<&mut ConvertController>,
            uri: &QString,
            target_name: &QString,
            pool_name: &QString,
            disk_format: &QString,
            nic_source_type: &QString,
            nic_source_value: &QString,
        );
    }

    impl cxx_qt::Threading for ConvertController {}
}

use core::pin::Pin;
use std::path::PathBuf;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::{QList, QString, QStringList};
use krustyvman_backend::{
    types::{ConvertNicConfig, DiskFormat, FirmwareType, NetworkSourceType},
    virtualbox::{
        convert_vbox_vm, parse_vbox, ConvertVBoxParams, VBoxConfig,
    },
    vmware::{
        convert_vmware_vm, extract_ova, parse_ovf, parse_vmx, ConvertVmParams, VmwareConfig,
    },
};

fn to_qstringlist<I: IntoIterator<Item = String>>(iter: I) -> QStringList {
    let mut list: QList<QString> = QList::default();
    for s in iter {
        list.append(QString::from(&s));
    }
    QStringList::from(&list)
}

fn firmware_label(f: FirmwareType) -> &'static str {
    match f {
        FirmwareType::Bios => "BIOS",
        FirmwareType::Efi => "EFI",
    }
}

pub struct ConvertControllerRust {
    source_kind: QString,
    source_path: QString,
    detected_name: QString,
    vcpus: u32,
    memory_mib: u64,
    firmware: QString,
    guest_os: QString,
    disk_paths: QStringList,
    disk_buses: QStringList,
    nic_macs: QStringList,
    nic_types: QStringList,
    nic_adapters: QStringList,
    running: bool,
    progress: f64,
    status_message: QString,
    last_error: QString,
    last_result: QString,

    // Internal — not exposed to QML. Holds the parsed config used as
    // input to convert_vmware_vm / convert_vbox_vm once the user
    // confirms the target settings.
    vmware_config: Option<VmwareConfig>,
    vbox_config: Option<VBoxConfig>,
    // Keep the OVA extraction tempdir alive until the conversion runs.
    // Dropped on `clear()` or on the next scan.
    _ova_tmp_dir: Option<PathBuf>,
}

impl Default for ConvertControllerRust {
    fn default() -> Self {
        Self {
            source_kind: QString::default(),
            source_path: QString::default(),
            detected_name: QString::default(),
            vcpus: 0,
            memory_mib: 0,
            firmware: QString::default(),
            guest_os: QString::default(),
            disk_paths: QStringList::default(),
            disk_buses: QStringList::default(),
            nic_macs: QStringList::default(),
            nic_types: QStringList::default(),
            nic_adapters: QStringList::default(),
            running: false,
            progress: 0.0,
            status_message: QString::default(),
            last_error: QString::default(),
            last_result: QString::default(),
            vmware_config: None,
            vbox_config: None,
            _ova_tmp_dir: None,
        }
    }
}

impl qobject::ConvertController {
    pub fn scan(mut self: Pin<&mut Self>, path: &QString) {
        let path_s = path.to_string();
        log::info!("ConvertController::scan path={path_s}");
        self.as_mut().reset_detected();

        let lower = path_s.to_lowercase();
        let result: Result<(), String> = if lower.ends_with(".vmx") {
            match parse_vmx(&path_s) {
                Ok(cfg) => {
                    self.as_mut().apply_vmware_config(&cfg);
                    self.as_mut().rust_mut().vmware_config = Some(cfg);
                    self.as_mut().set_source_kind(QString::from("vmware"));
                    Ok(())
                }
                Err(e) => Err(format!("{e}")),
            }
        } else if lower.ends_with(".ovf") {
            match parse_ovf(&path_s) {
                Ok(cfg) => {
                    self.as_mut().apply_vmware_config(&cfg);
                    self.as_mut().rust_mut().vmware_config = Some(cfg);
                    self.as_mut().set_source_kind(QString::from("vmware"));
                    Ok(())
                }
                Err(e) => Err(format!("{e}")),
            }
        } else if lower.ends_with(".ova") {
            match extract_ova(&path_s) {
                Ok((cfg, tmp)) => {
                    self.as_mut().apply_vmware_config(&cfg);
                    self.as_mut().rust_mut().vmware_config = Some(cfg);
                    self.as_mut().rust_mut()._ova_tmp_dir = Some(tmp);
                    self.as_mut().set_source_kind(QString::from("vmware"));
                    Ok(())
                }
                Err(e) => Err(format!("{e}")),
            }
        } else if lower.ends_with(".vbox") {
            match parse_vbox(&path_s) {
                Ok(cfg) => {
                    self.as_mut().apply_vbox_config(&cfg);
                    self.as_mut().rust_mut().vbox_config = Some(cfg);
                    self.as_mut().set_source_kind(QString::from("virtualbox"));
                    Ok(())
                }
                Err(e) => Err(format!("{e}")),
            }
        } else {
            Err("Unsupported file type — expected .vmx, .ovf, .ova, or .vbox".to_string())
        };

        match result {
            Ok(()) => {
                self.as_mut().set_source_path(QString::from(&path_s));
                self.as_mut().set_last_error(QString::default());
            }
            Err(msg) => {
                log::warn!("ConvertController::scan failed: {msg}");
                self.as_mut().set_last_error(QString::from(&msg));
            }
        }
    }

    pub fn clear(mut self: Pin<&mut Self>) {
        self.as_mut().reset_detected();
        self.as_mut().set_last_error(QString::default());
        self.as_mut().set_last_result(QString::default());
        self.as_mut().set_status_message(QString::default());
        self.as_mut().set_progress(0.0);
    }

    pub fn convert(
        mut self: Pin<&mut Self>,
        uri: &QString,
        target_name: &QString,
        pool_name: &QString,
        disk_format: &QString,
        nic_source_type: &QString,
        nic_source_value: &QString,
    ) {
        if *self.as_ref().running() {
            log::warn!("ConvertController::convert refused — already running");
            return;
        }
        if self.as_ref().source_kind().to_string().is_empty() {
            self.as_mut()
                .set_last_error(QString::from("No source scanned"));
            return;
        }

        let target_name_s = target_name.to_string();
        if target_name_s.trim().is_empty() {
            self.as_mut()
                .set_last_error(QString::from("Target name is required"));
            return;
        }
        let pool_name_s = pool_name.to_string();
        if pool_name_s.trim().is_empty() {
            self.as_mut()
                .set_last_error(QString::from("Target pool is required"));
            return;
        }

        let disk_format = match disk_format.to_string().as_str() {
            "raw" => DiskFormat::Raw,
            _ => DiskFormat::Qcow2,
        };
        let source_type = match nic_source_type.to_string().as_str() {
            "bridge" => NetworkSourceType::Bridge,
            "macvtap" => NetworkSourceType::Macvtap,
            "vdpa" => NetworkSourceType::Vdpa,
            _ => NetworkSourceType::VirtualNetwork,
        };
        let source_value = nic_source_value.to_string();
        let uri_s = uri.to_string();
        let kind = self.as_ref().source_kind().to_string();

        // Move the cached config out. On failure we'll leave it moved —
        // the user would need to re-scan, which matches behavior of a
        // one-shot conversion flow.
        let vmware_cfg = self.as_mut().rust_mut().vmware_config.take();
        let vbox_cfg = self.as_mut().rust_mut().vbox_config.take();

        self.as_mut().set_running(true);
        self.as_mut().set_progress(0.0);
        self.as_mut().set_status_message(QString::default());
        self.as_mut().set_last_error(QString::default());
        self.as_mut().set_last_result(QString::default());

        let qt_thread = self.as_ref().qt_thread();
        let qt_thread_progress = qt_thread.clone();

        std::thread::spawn(move || {
            let progress = move |frac: f64, msg: &str| {
                let msg_owned = msg.to_string();
                let _ = qt_thread_progress.queue(move |mut qobj| {
                    qobj.as_mut().set_progress(frac);
                    qobj.as_mut().set_status_message(QString::from(&msg_owned));
                });
            };

            let result: Result<String, String> = match kind.as_str() {
                "vmware" => {
                    let Some(cfg) = vmware_cfg else {
                        return_err(&qt_thread, "VMware config missing".to_string());
                        return;
                    };
                    let nic_configs: Vec<ConvertNicConfig> = cfg
                        .nics
                        .iter()
                        .map(|n| ConvertNicConfig {
                            source_type,
                            source_value: source_value.clone(),
                            mac_address: n.mac_address.clone(),
                        })
                        .collect();
                    let params = ConvertVmParams {
                        vmware_config: cfg,
                        target_name: target_name_s.clone(),
                        disk_format,
                        pool_name: pool_name_s.clone(),
                        nic_configs,
                    };
                    convert_vmware_vm(&uri_s, &params, &progress).map_err(|e| format!("{e}"))
                }
                "virtualbox" => {
                    let Some(cfg) = vbox_cfg else {
                        return_err(&qt_thread, "VirtualBox config missing".to_string());
                        return;
                    };
                    let nic_configs: Vec<ConvertNicConfig> = cfg
                        .nics
                        .iter()
                        .map(|n| ConvertNicConfig {
                            source_type,
                            source_value: source_value.clone(),
                            mac_address: n.mac_address.clone(),
                        })
                        .collect();
                    let params = ConvertVBoxParams {
                        vbox_config: cfg,
                        target_name: target_name_s.clone(),
                        disk_format,
                        pool_name: pool_name_s.clone(),
                        nic_configs,
                    };
                    convert_vbox_vm(&uri_s, &params, &progress).map_err(|e| format!("{e}"))
                }
                other => Err(format!("Unknown source kind: {other}")),
            };

            let _ = qt_thread.queue(move |mut qobj| {
                qobj.as_mut().set_running(false);
                match result {
                    Ok(name) => {
                        qobj.as_mut().set_progress(1.0);
                        qobj.as_mut()
                            .set_status_message(QString::from("Conversion complete"));
                        qobj.as_mut().set_last_result(QString::from(&name));
                        log::info!("ConvertController::convert complete name={name}");
                    }
                    Err(msg) => {
                        log::warn!("convert_vm: {msg}");
                        qobj.as_mut()
                            .set_last_error(QString::from(&format!("convert_vm: {msg}")));
                    }
                }
            });
        });
    }

    fn reset_detected(mut self: Pin<&mut Self>) {
        self.as_mut().set_source_kind(QString::default());
        self.as_mut().set_source_path(QString::default());
        self.as_mut().set_detected_name(QString::default());
        self.as_mut().set_vcpus(0);
        self.as_mut().set_memory_mib(0);
        self.as_mut().set_firmware(QString::default());
        self.as_mut().set_guest_os(QString::default());
        self.as_mut().set_disk_paths(QStringList::default());
        self.as_mut().set_disk_buses(QStringList::default());
        self.as_mut().set_nic_macs(QStringList::default());
        self.as_mut().set_nic_types(QStringList::default());
        self.as_mut().set_nic_adapters(QStringList::default());
        self.as_mut().rust_mut().vmware_config = None;
        self.as_mut().rust_mut().vbox_config = None;
        self.as_mut().rust_mut()._ova_tmp_dir = None;
    }

    fn apply_vmware_config(mut self: Pin<&mut Self>, cfg: &VmwareConfig) {
        self.as_mut().set_detected_name(QString::from(&cfg.name));
        self.as_mut().set_vcpus(cfg.vcpus);
        self.as_mut().set_memory_mib(cfg.memory_mib);
        self.as_mut()
            .set_firmware(QString::from(firmware_label(cfg.firmware)));
        self.as_mut().set_guest_os(QString::from(
            cfg.guest_os.as_deref().unwrap_or(""),
        ));
        self.as_mut().set_disk_paths(to_qstringlist(
            cfg.disks.iter().map(|d| d.vmdk_path.clone()),
        ));
        self.as_mut().set_disk_buses(to_qstringlist(
            cfg.disks.iter().map(|d| d.bus_type.clone()),
        ));
        self.as_mut().set_nic_macs(to_qstringlist(
            cfg.nics
                .iter()
                .map(|n| n.mac_address.clone().unwrap_or_default()),
        ));
        self.as_mut().set_nic_types(to_qstringlist(
            cfg.nics.iter().map(|n| n.connection_type.clone()),
        ));
        self.as_mut().set_nic_adapters(to_qstringlist(
            cfg.nics.iter().map(|n| n.adapter_type.clone()),
        ));
    }

    fn apply_vbox_config(mut self: Pin<&mut Self>, cfg: &VBoxConfig) {
        self.as_mut().set_detected_name(QString::from(&cfg.name));
        self.as_mut().set_vcpus(cfg.vcpus);
        self.as_mut().set_memory_mib(cfg.memory_mib);
        self.as_mut()
            .set_firmware(QString::from(firmware_label(cfg.firmware)));
        self.as_mut().set_guest_os(QString::from(
            cfg.guest_os.as_deref().unwrap_or(""),
        ));
        self.as_mut().set_disk_paths(to_qstringlist(
            cfg.disks.iter().map(|d| d.source_path.clone()),
        ));
        self.as_mut().set_disk_buses(to_qstringlist(
            cfg.disks.iter().map(|d| d.bus_type.clone()),
        ));
        self.as_mut().set_nic_macs(to_qstringlist(
            cfg.nics
                .iter()
                .map(|n| n.mac_address.clone().unwrap_or_default()),
        ));
        self.as_mut().set_nic_types(to_qstringlist(
            cfg.nics.iter().map(|n| n.attachment_type.clone()),
        ));
        self.as_mut().set_nic_adapters(to_qstringlist(
            cfg.nics.iter().map(|n| n.adapter_type.clone()),
        ));
    }
}

/// Helper: queue a running=false + error message back to the Qt thread
/// from inside the worker when we bail out early.
fn return_err(
    qt_thread: &cxx_qt::CxxQtThread<qobject::ConvertController>,
    msg: String,
) {
    let _ = qt_thread.queue(move |mut qobj| {
        qobj.as_mut().set_running(false);
        qobj.as_mut()
            .set_last_error(QString::from(&format!("convert_vm: {msg}")));
    });
}
