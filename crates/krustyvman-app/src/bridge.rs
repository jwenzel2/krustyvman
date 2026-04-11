// Phase 2: AppController bridge — top-level QObject that QML talks to.
//
// Surface (intentionally small for the first vertical slice):
//   Q_PROPERTY  currentUri      QString    libvirt connection URI
//   Q_PROPERTY  lastError       QString    most recent backend error (sticky)
//   Q_PROPERTY  vmCount         qsizetype  parallel-array length
//   Q_PROPERTY  vmNames         QStringList
//   Q_PROPERTY  vmUuids         QStringList
//   Q_PROPERTY  vmStates        QStringList   ("Running", "Shutoff", ...)
//   Q_PROPERTY  vmSubtitles     QStringList   ("Running - 4 vCPUs, 4096 MiB")
//   Q_INVOKABLE refresh()                  reload the VM list from libvirt
//   Q_INVOKABLE setUri(uri)                switch connection + refresh
//
// Parallel-array shape is deliberate: it lets QML iterate via a Repeater
// indexed by row without forcing us to ship a full QAbstractListModel
// subclass yet. We swap to a real list model in a follow-up once
// row-level diffing actually matters (a few hundred VMs+).

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;

        include!("cxx-qt-lib/qstringlist.h");
        type QStringList = cxx_qt_lib::QStringList;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        #[qproperty(QString, current_uri)]
        #[qproperty(QString, last_error)]
        #[qproperty(QStringList, vm_names)]
        #[qproperty(QStringList, vm_uuids)]
        #[qproperty(QStringList, vm_states)]
        #[qproperty(QStringList, vm_subtitles)]
        type AppController = super::AppControllerRust;

        #[qinvokable]
        fn refresh(self: Pin<&mut AppController>);

        #[qinvokable]
        fn set_uri(self: Pin<&mut AppController>, uri: &QString);
    }
}

use core::pin::Pin;

use cxx_qt_lib::{QList, QString, QStringList};
use krustyvman_backend::connection::list_all_vms;

fn to_qstringlist<I: IntoIterator<Item = String>>(iter: I) -> QStringList {
    let mut list: QList<QString> = QList::default();
    for s in iter {
        list.append(QString::from(&s));
    }
    QStringList::from(&list)
}

pub struct AppControllerRust {
    current_uri: QString,
    last_error: QString,
    vm_names: QStringList,
    vm_uuids: QStringList,
    vm_states: QStringList,
    vm_subtitles: QStringList,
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
            vm_names: QStringList::default(),
            vm_uuids: QStringList::default(),
            vm_states: QStringList::default(),
            vm_subtitles: QStringList::default(),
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

        match list_all_vms(&uri) {
            Ok(vms) => {
                let names = to_qstringlist(vms.iter().map(|v| v.name.clone()));
                let uuids = to_qstringlist(vms.iter().map(|v| v.uuid.clone()));
                let states = to_qstringlist(vms.iter().map(|v| v.state.to_string()));
                let subtitles = to_qstringlist(vms.iter().map(|v| v.subtitle()));
                self.as_mut().set_vm_names(names);
                self.as_mut().set_vm_uuids(uuids);
                self.as_mut().set_vm_states(states);
                self.as_mut().set_vm_subtitles(subtitles);
                self.as_mut().set_last_error(QString::default());
                log::info!("AppController::refresh ok ({} vms)", vms.len());
            }
            Err(e) => {
                let msg = format!("{e}");
                log::warn!("AppController::refresh failed: {msg}");
                self.as_mut().set_last_error(QString::from(&msg));
            }
        }
    }

    /// Switch to a different libvirt URI and immediately refresh.
    pub fn set_uri(mut self: Pin<&mut Self>, uri: &QString) {
        self.as_mut().set_current_uri(uri.clone());
        self.refresh();
    }
}
