// Phase 2 slice 2: AppController bridge with polling timer + VM actions.
//
// Surface:
//   Q_PROPERTY  currentUri      QString    libvirt connection URI
//   Q_PROPERTY  lastError       QString    most recent backend error (sticky)
//   Q_PROPERTY  availableUris   QStringList   well-known qemu URIs
//   Q_PROPERTY  vmNames/Uuids/States/Subtitles  parallel VM lists
//   Q_INVOKABLE refresh()                  reload the VM list from libvirt
//   Q_INVOKABLE setUri(uri)                switch connection + refresh
//   Q_INVOKABLE startPolling()             idempotent: start the 2s refresh tick
//   Q_INVOKABLE startVm(uuid) / shutdownVm / forceStopVm /
//               pauseVm / resumeVm / rebootVm / launchConsole
//
// The polling tick runs on a background std::thread that calls
// CxxQtThread::queue() every 2s to marshal a refresh() back to the Qt
// thread. This replaces the GTK4 build's glib::timeout_add_seconds_local
// without pulling in glib at all.
//
// VM action invokables run synchronously on the Qt thread — every backend
// fn here is a single libvirt RPC and returns in milliseconds. If we ever
// need long actions (live migration, full backup) those go on the worker
// thread via the same qt_thread() pattern.

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;

        include!("cxx-qt-lib/qstringlist.h");
        type QStringList = cxx_qt_lib::QStringList;
    }

    // auto_cxx_name converts every snake_case Rust identifier inside this
    // block (properties, invokables, signals) to camelCase on the C++/QML
    // side. So `current_uri` is reachable from QML as `currentUri`,
    // `start_polling()` as `startPolling()`, etc. Without this attribute
    // QML would have to use the Rust snake_case names verbatim — convention
    // for Qt is camelCase, so we keep the C++ surface idiomatic and the
    // Rust impl idiomatic at the cost of one attribute.
    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        #[qproperty(QString, current_uri)]
        #[qproperty(QString, last_error)]
        #[qproperty(QStringList, available_uris)]
        #[qproperty(QStringList, vm_names)]
        #[qproperty(QStringList, vm_uuids)]
        #[qproperty(QStringList, vm_states)]
        #[qproperty(QStringList, vm_subtitles)]
        #[qproperty(QStringList, pool_names)]
        #[qproperty(QStringList, pool_uuids)]
        #[qproperty(QStringList, pool_states)]
        #[qproperty(QStringList, pool_subtitles)]
        #[qproperty(QStringList, net_names)]
        #[qproperty(QStringList, net_uuids)]
        #[qproperty(QStringList, net_states)]
        #[qproperty(QStringList, net_subtitles)]
        type AppController = super::AppControllerRust;

        #[qinvokable]
        fn refresh(self: Pin<&mut AppController>);

        #[qinvokable]
        fn set_uri(self: Pin<&mut AppController>, uri: &QString);

        #[qinvokable]
        fn start_polling(self: Pin<&mut AppController>);

        #[qinvokable]
        fn start_vm(self: Pin<&mut AppController>, uuid: &QString);

        #[qinvokable]
        fn shutdown_vm(self: Pin<&mut AppController>, uuid: &QString);

        #[qinvokable]
        fn force_stop_vm(self: Pin<&mut AppController>, uuid: &QString);

        #[qinvokable]
        fn pause_vm(self: Pin<&mut AppController>, uuid: &QString);

        #[qinvokable]
        fn resume_vm(self: Pin<&mut AppController>, uuid: &QString);

        /// Wake a PM-suspended (S3/S4) VM via `virDomainPMWakeup`.
        /// `resumeVm` only works for the `Paused` state — for `Suspended`
        /// the guest needs to be woken from its power state.
        #[qinvokable]
        fn wake_vm(self: Pin<&mut AppController>, uuid: &QString);

        #[qinvokable]
        fn reboot_vm(self: Pin<&mut AppController>, uuid: &QString);

        #[qinvokable]
        fn launch_console(self: Pin<&mut AppController>, uuid: &QString);

        #[qinvokable]
        fn start_pool(self: Pin<&mut AppController>, uuid: &QString);

        #[qinvokable]
        fn stop_pool(self: Pin<&mut AppController>, uuid: &QString);

        #[qinvokable]
        fn refresh_pool(self: Pin<&mut AppController>, uuid: &QString);

        #[qinvokable]
        fn delete_pool(self: Pin<&mut AppController>, uuid: &QString);

        /// Define a new storage pool. `pool_type` is the libvirt type
        /// string ("dir", "fs", "netfs", "logical", "iscsi", "disk").
        /// Type-specific fields that don't apply can be empty.
        #[qinvokable]
        fn create_pool(
            self: Pin<&mut AppController>,
            name: &QString,
            pool_type: &QString,
            target_path: &QString,
            source_device: &QString,
            source_host: &QString,
            source_dir: &QString,
            source_name: &QString,
            source_format: &QString,
        );

        #[qinvokable]
        fn start_network(self: Pin<&mut AppController>, uuid: &QString);

        #[qinvokable]
        fn stop_network(self: Pin<&mut AppController>, uuid: &QString);

        #[qinvokable]
        fn delete_network(self: Pin<&mut AppController>, uuid: &QString);

        /// Define a new virtual network. `forward_mode` is one of
        /// "nat", "route", "bridge", "open", "isolated". Unused fields
        /// for the selected mode can be empty.
        #[qinvokable]
        fn create_network(
            self: Pin<&mut AppController>,
            name: &QString,
            forward_mode: &QString,
            bridge_name: &QString,
            ip_address: &QString,
            ip_netmask: &QString,
            dhcp_enabled: bool,
            dhcp_start: &QString,
            dhcp_end: &QString,
        );

        /// Rename a shutoff VM. Libvirt requires the domain to be undefined
        /// and redefined with a new <name>, so the VM must not be running.
        #[qinvokable]
        fn rename_vm(
            self: Pin<&mut AppController>,
            uuid: &QString,
            new_name: &QString,
        );

        /// Delete (undefine) a VM. If `delete_storage` is true, all
        /// non-cdrom disk volumes backing the VM are also removed.
        #[qinvokable]
        fn delete_vm(
            self: Pin<&mut AppController>,
            uuid: &QString,
            delete_storage: bool,
        );

        /// Clone a shutoff VM. If `full_clone` is true, disk images are
        /// copied via `qemu-img convert`; otherwise linked clones with
        /// backing stores are created via `qemu-img create -b`.
        #[qinvokable]
        fn clone_vm(
            self: Pin<&mut AppController>,
            uuid: &QString,
            new_name: &QString,
            full_clone: bool,
        );

        /// Create a new VM. All enum-shaped fields come in as strings that
        /// are parsed on the Rust side. Empty `iso_path` / `os_variant_id`
        /// map to `None`. On success the VM list is refreshed.
        #[qinvokable]
        fn create_vm(
            self: Pin<&mut AppController>,
            name: &QString,
            vcpus: u32,
            memory_mib: u64,
            disk_size_gib: u64,
            disk_format: &QString,
            firmware: &QString,
            iso_path: &QString,
            net_source_type: &QString,
            net_source_value: &QString,
            net_model: &QString,
            tpm_model: &QString,
            os_variant_id: &QString,
        );
    }

    impl cxx_qt::Threading for AppController {}
}

use core::pin::Pin;
use std::time::Duration;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::{QList, QString, QStringList};
use krustyvman_backend::{
    connection::list_all_vms,
    domain,
    domain_xml::{create_vm as backend_create_vm, NewVmParams},
    error::AppError,
    network::{
        create_network as backend_create_network, delete_network as backend_delete_network,
        list_all_networks, start_network as backend_start_network,
        stop_network as backend_stop_network,
    },
    storage::{
        create_pool as backend_create_pool, delete_pool as backend_delete_pool, list_all_pools,
        refresh_pool as backend_refresh_pool, start_pool as backend_start_pool,
        stop_pool as backend_stop_pool,
    },
    types::{
        DiskFormat, FirmwareType, ForwardMode, NetworkCreateParams, NetworkModel,
        NetworkSourceType, NewVmNetworkConfig, PoolCreateParams, TpmModel,
    },
};

fn to_qstringlist<I: IntoIterator<Item = String>>(iter: I) -> QStringList {
    let mut list: QList<QString> = QList::default();
    for s in iter {
        list.append(QString::from(&s));
    }
    QStringList::from(&list)
}

fn well_known_uris() -> QStringList {
    to_qstringlist(
        ["qemu:///system", "qemu:///session"]
            .iter()
            .map(|s| s.to_string()),
    )
}

pub struct AppControllerRust {
    current_uri: QString,
    last_error: QString,
    available_uris: QStringList,
    vm_names: QStringList,
    vm_uuids: QStringList,
    vm_states: QStringList,
    vm_subtitles: QStringList,
    pool_names: QStringList,
    pool_uuids: QStringList,
    pool_states: QStringList,
    pool_subtitles: QStringList,
    net_names: QStringList,
    net_uuids: QStringList,
    net_states: QStringList,
    net_subtitles: QStringList,
    polling_started: bool,
}

impl Default for AppControllerRust {
    fn default() -> Self {
        // KRUSTYVMAN_URI overrides the default libvirt URI for development
        // and for users who want to point at a non-system connection.
        let default_uri = std::env::var("KRUSTYVMAN_URI")
            .unwrap_or_else(|_| "qemu:///system".to_string());
        Self {
            current_uri: QString::from(&default_uri),
            last_error: QString::default(),
            available_uris: well_known_uris(),
            vm_names: QStringList::default(),
            vm_uuids: QStringList::default(),
            vm_states: QStringList::default(),
            vm_subtitles: QStringList::default(),
            pool_names: QStringList::default(),
            pool_uuids: QStringList::default(),
            pool_states: QStringList::default(),
            pool_subtitles: QStringList::default(),
            net_names: QStringList::default(),
            net_uuids: QStringList::default(),
            net_states: QStringList::default(),
            net_subtitles: QStringList::default(),
            polling_started: false,
        }
    }
}

impl qobject::AppController {
    /// Reload the VM list from libvirt using the currently-selected URI.
    /// On success the four parallel QStringLists are replaced atomically and
    /// `lastError` is cleared. On failure the lists are left untouched and
    /// `lastError` is set so QML can surface it.
    pub fn refresh(mut self: Pin<&mut Self>) {
        let uri = self.as_ref().current_uri().to_string();
        log::debug!("AppController::refresh uri={uri}");

        let mut first_err: Option<String> = None;

        match list_all_vms(&uri) {
            Ok(vms) => {
                self.as_mut()
                    .set_vm_names(to_qstringlist(vms.iter().map(|v| v.name.clone())));
                self.as_mut()
                    .set_vm_uuids(to_qstringlist(vms.iter().map(|v| v.uuid.clone())));
                self.as_mut()
                    .set_vm_states(to_qstringlist(vms.iter().map(|v| v.state.to_string())));
                self.as_mut()
                    .set_vm_subtitles(to_qstringlist(vms.iter().map(|v| v.subtitle())));
                log::debug!("AppController::refresh vms ok ({})", vms.len());
            }
            Err(e) => {
                let msg = format!("list_all_vms: {e}");
                log::warn!("{msg}");
                first_err.get_or_insert(msg);
            }
        }

        match list_all_pools(&uri) {
            Ok(pools) => {
                self.as_mut()
                    .set_pool_names(to_qstringlist(pools.iter().map(|p| p.name.clone())));
                self.as_mut()
                    .set_pool_uuids(to_qstringlist(pools.iter().map(|p| p.uuid.clone())));
                self.as_mut()
                    .set_pool_states(to_qstringlist(pools.iter().map(|p| p.state.to_string())));
                self.as_mut()
                    .set_pool_subtitles(to_qstringlist(pools.iter().map(|p| p.subtitle())));
                log::debug!("AppController::refresh pools ok ({})", pools.len());
            }
            Err(e) => {
                let msg = format!("list_all_pools: {e}");
                log::warn!("{msg}");
                first_err.get_or_insert(msg);
            }
        }

        match list_all_networks(&uri) {
            Ok(nets) => {
                self.as_mut()
                    .set_net_names(to_qstringlist(nets.iter().map(|n| n.name.clone())));
                self.as_mut()
                    .set_net_uuids(to_qstringlist(nets.iter().map(|n| n.uuid.clone())));
                self.as_mut()
                    .set_net_states(to_qstringlist(nets.iter().map(|n| n.state.to_string())));
                self.as_mut()
                    .set_net_subtitles(to_qstringlist(nets.iter().map(|n| n.subtitle())));
                log::debug!("AppController::refresh networks ok ({})", nets.len());
            }
            Err(e) => {
                let msg = format!("list_all_networks: {e}");
                log::warn!("{msg}");
                first_err.get_or_insert(msg);
            }
        }

        match first_err {
            Some(msg) => self.as_mut().set_last_error(QString::from(&msg)),
            None => self.as_mut().set_last_error(QString::default()),
        }
    }

    /// Switch to a different libvirt URI and immediately refresh.
    pub fn set_uri(mut self: Pin<&mut Self>, uri: &QString) {
        self.as_mut().set_current_uri(uri.clone());
        self.refresh();
    }

    /// Idempotently spawn the 2-second polling thread. QML calls this from
    /// `Component.onCompleted`. The background thread holds a CxxQtThread
    /// handle and queues `refresh()` back onto the Qt event loop on every
    /// tick — direct equivalent of glib::timeout_add_seconds_local from the
    /// GTK4 build, with no glib involved.
    pub fn start_polling(mut self: Pin<&mut Self>) {
        if self.as_ref().rust().polling_started {
            return;
        }
        self.as_mut().rust_mut().polling_started = true;

        let qt_thread = self.as_ref().qt_thread();
        std::thread::spawn(move || {
            log::debug!("AppController polling thread started");
            while !qt_thread.is_destroyed() {
                std::thread::sleep(Duration::from_secs(2));
                if qt_thread
                    .queue(|qobj| qobj.refresh())
                    .is_err()
                {
                    break;
                }
            }
            log::debug!("AppController polling thread exiting");
        });
    }

    pub fn start_vm(self: Pin<&mut Self>, uuid: &QString) {
        self.run_action("start_vm", uuid, domain::start_vm);
    }

    pub fn shutdown_vm(self: Pin<&mut Self>, uuid: &QString) {
        self.run_action("shutdown_vm", uuid, domain::shutdown_vm);
    }

    pub fn force_stop_vm(self: Pin<&mut Self>, uuid: &QString) {
        self.run_action("force_stop_vm", uuid, domain::force_stop_vm);
    }

    pub fn pause_vm(self: Pin<&mut Self>, uuid: &QString) {
        self.run_action("pause_vm", uuid, domain::pause_vm);
    }

    pub fn resume_vm(self: Pin<&mut Self>, uuid: &QString) {
        self.run_action("resume_vm", uuid, domain::resume_vm);
    }

    pub fn wake_vm(self: Pin<&mut Self>, uuid: &QString) {
        self.run_action("wake_vm", uuid, domain::wake_vm);
    }

    pub fn reboot_vm(self: Pin<&mut Self>, uuid: &QString) {
        self.run_action("reboot_vm", uuid, domain::reboot_vm);
    }

    pub fn start_pool(self: Pin<&mut Self>, uuid: &QString) {
        self.run_action("start_pool", uuid, backend_start_pool);
    }

    pub fn stop_pool(self: Pin<&mut Self>, uuid: &QString) {
        self.run_action("stop_pool", uuid, backend_stop_pool);
    }

    pub fn refresh_pool(self: Pin<&mut Self>, uuid: &QString) {
        self.run_action("refresh_pool", uuid, backend_refresh_pool);
    }

    pub fn delete_pool(self: Pin<&mut Self>, uuid: &QString) {
        self.run_action("delete_pool", uuid, backend_delete_pool);
    }

    pub fn create_pool(
        mut self: Pin<&mut Self>,
        name: &QString,
        pool_type: &QString,
        target_path: &QString,
        source_device: &QString,
        source_host: &QString,
        source_dir: &QString,
        source_name: &QString,
        source_format: &QString,
    ) {
        let uri = self.as_ref().current_uri().to_string();
        let name_s = name.to_string();
        let pool_type_s = pool_type.to_string();
        log::info!("AppController::create_pool name={name_s} type={pool_type_s}");
        let params = PoolCreateParams {
            target_path: target_path.to_string(),
            source_device: source_device.to_string(),
            source_host: source_host.to_string(),
            source_dir: source_dir.to_string(),
            source_name: source_name.to_string(),
            source_format: source_format.to_string(),
        };
        match backend_create_pool(&uri, &name_s, &pool_type_s, &params) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
            }
            Err(e) => {
                let msg = format!("create_pool: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
            }
        }
        self.refresh();
    }

    pub fn start_network(self: Pin<&mut Self>, uuid: &QString) {
        self.run_action("start_network", uuid, backend_start_network);
    }

    pub fn stop_network(self: Pin<&mut Self>, uuid: &QString) {
        self.run_action("stop_network", uuid, backend_stop_network);
    }

    pub fn delete_network(self: Pin<&mut Self>, uuid: &QString) {
        self.run_action("delete_network", uuid, backend_delete_network);
    }

    #[allow(clippy::too_many_arguments)]
    pub fn create_network(
        mut self: Pin<&mut Self>,
        name: &QString,
        forward_mode: &QString,
        bridge_name: &QString,
        ip_address: &QString,
        ip_netmask: &QString,
        dhcp_enabled: bool,
        dhcp_start: &QString,
        dhcp_end: &QString,
    ) {
        let uri = self.as_ref().current_uri().to_string();
        let name_s = name.to_string();
        log::info!("AppController::create_network name={name_s}");
        let params = NetworkCreateParams {
            name: name_s,
            forward_mode: ForwardMode::from_str(&forward_mode.to_string()),
            bridge_name: bridge_name.to_string(),
            ip_address: ip_address.to_string(),
            ip_netmask: ip_netmask.to_string(),
            dhcp_enabled,
            dhcp_start: dhcp_start.to_string(),
            dhcp_end: dhcp_end.to_string(),
        };
        match backend_create_network(&uri, &params) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
            }
            Err(e) => {
                let msg = format!("create_network: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
            }
        }
        self.refresh();
    }

    #[allow(clippy::too_many_arguments)]
    pub fn create_vm(
        mut self: Pin<&mut Self>,
        name: &QString,
        vcpus: u32,
        memory_mib: u64,
        disk_size_gib: u64,
        disk_format: &QString,
        firmware: &QString,
        iso_path: &QString,
        net_source_type: &QString,
        net_source_value: &QString,
        net_model: &QString,
        tpm_model: &QString,
        os_variant_id: &QString,
    ) {
        let uri = self.as_ref().current_uri().to_string();
        let name_s = name.to_string();
        log::info!("AppController::create_vm name={name_s} uri={uri}");

        let disk_format = match disk_format.to_string().as_str() {
            "raw" => DiskFormat::Raw,
            _ => DiskFormat::Qcow2,
        };
        let firmware = FirmwareType::from_str(&firmware.to_string());
        let source_type = match net_source_type.to_string().as_str() {
            "bridge" => NetworkSourceType::Bridge,
            "macvtap" => NetworkSourceType::Macvtap,
            "vdpa" => NetworkSourceType::Vdpa,
            _ => NetworkSourceType::VirtualNetwork,
        };
        let model = match net_model.to_string().as_str() {
            "e1000" => NetworkModel::E1000,
            "e1000e" => NetworkModel::E1000e,
            "rtl8139" => NetworkModel::Rtl8139,
            "vmxnet3" => NetworkModel::Vmxnet3,
            _ => NetworkModel::Virtio,
        };
        let tpm_model = match tpm_model.to_string().as_str() {
            "tpm-crb" => Some(TpmModel::Crb),
            "tpm-tis" => Some(TpmModel::Tis),
            _ => None,
        };
        let iso = {
            let s = iso_path.to_string();
            if s.is_empty() { None } else { Some(s) }
        };
        let os_id = {
            let s = os_variant_id.to_string();
            if s.is_empty() { None } else { Some(s) }
        };

        let params = NewVmParams {
            name: name_s,
            vcpus,
            memory_mib,
            disk_size_gib,
            disk_format,
            iso_path: iso,
            firmware,
            network: NewVmNetworkConfig {
                source_type,
                source_value: net_source_value.to_string(),
                model,
            },
            tpm_model,
            os_variant_id: os_id,
        };

        match backend_create_vm(&uri, &params) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
                log::info!("create_vm ok");
            }
            Err(e) => {
                let msg = format!("create_vm: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
            }
        }
        self.refresh();
    }

    pub fn rename_vm(mut self: Pin<&mut Self>, uuid: &QString, new_name: &QString) {
        let uri = self.as_ref().current_uri().to_string();
        let uuid_s = uuid.to_string();
        let name_s = new_name.to_string();
        log::info!("AppController::rename_vm uuid={uuid_s} new_name={name_s}");
        match domain::rename_domain(&uri, &uuid_s, &name_s) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
            }
            Err(e) => {
                let msg = format!("rename_vm: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
            }
        }
        self.refresh();
    }

    pub fn delete_vm(
        mut self: Pin<&mut Self>,
        uuid: &QString,
        delete_storage: bool,
    ) {
        let uri = self.as_ref().current_uri().to_string();
        let uuid_s = uuid.to_string();
        log::info!(
            "AppController::delete_vm uuid={uuid_s} delete_storage={delete_storage}"
        );
        let result = if delete_storage {
            match domain::get_vm_disk_paths(&uri, &uuid_s) {
                Ok(paths) => domain::delete_vm_with_storage(&uri, &uuid_s, paths),
                Err(e) => Err(e),
            }
        } else {
            domain::delete_vm(&uri, &uuid_s)
        };
        match result {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
            }
            Err(e) => {
                let msg = format!("delete_vm: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
            }
        }
        self.refresh();
    }

    pub fn clone_vm(
        mut self: Pin<&mut Self>,
        uuid: &QString,
        new_name: &QString,
        full_clone: bool,
    ) {
        let uri = self.as_ref().current_uri().to_string();
        let uuid_s = uuid.to_string();
        let name_s = new_name.to_string();
        log::info!(
            "AppController::clone_vm uuid={uuid_s} new_name={name_s} full={full_clone}"
        );
        match domain::clone_domain(&uri, &uuid_s, &name_s, full_clone) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
            }
            Err(e) => {
                let msg = format!("clone_vm: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
            }
        }
        self.refresh();
    }

    pub fn launch_console(self: Pin<&mut Self>, uuid: &QString) {
        // Console launch fork-execs krustyvman-viewer; no refresh needed.
        let uri = self.as_ref().current_uri().to_string();
        let uuid_s = uuid.to_string();
        log::info!("AppController::launch_console uuid={uuid_s}");
        if let Err(e) = domain::launch_console(&uri, &uuid_s) {
            let msg = format!("launch_console: {e}");
            log::warn!("{msg}");
            self.set_last_error(QString::from(&msg));
        }
    }

    /// Helper for the start/stop/pause/etc invokables: call the backend fn,
    /// surface any error to lastError, then refresh the list so the UI
    /// reflects the new state immediately (instead of waiting for the next
    /// 2s polling tick).
    fn run_action<F>(mut self: Pin<&mut Self>, label: &str, uuid: &QString, f: F)
    where
        F: FnOnce(&str, &str) -> Result<(), AppError>,
    {
        let uri = self.as_ref().current_uri().to_string();
        let uuid_s = uuid.to_string();
        log::info!("AppController::{label} uuid={uuid_s}");
        match f(&uri, &uuid_s) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
            }
            Err(e) => {
                let msg = format!("{label}: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
            }
        }
        self.refresh();
    }
}
