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
        type VmDetails = super::VmDetailsRust;

        #[qinvokable]
        fn load_from_uuid(self: Pin<&mut VmDetails>, uri: &QString, uuid: &QString);

        #[qinvokable]
        fn clear(self: Pin<&mut VmDetails>);
    }
}

use core::pin::Pin;

use cxx_qt_lib::{QList, QString, QStringList};
use krustyvman_backend::{
    domain::get_domain_xml,
    domain_xml::parse_domain_xml,
};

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

        self.as_mut().set_last_error(QString::default());
        self.as_mut().set_loaded(true);
        log::debug!(
            "VmDetails::load_from_uuid ok name={} disks={} nics={}",
            details.name,
            details.disks.len(),
            details.networks.len()
        );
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
