// Phase 2 slice 6: Snapshots bridge — per-VM snapshot list + actions.
//
// Exposed as a QML singleton. Call `Snapshots.loadFor(uri, uuid)` to
// populate the parallel lists for a VM; then create/revert/delete via
// the invokables. Each mutating action re-runs the list fetch so the
// UI updates immediately without waiting on any polling tick.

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
        #[qproperty(QString, current_uri)]
        #[qproperty(QString, current_uuid)]
        #[qproperty(QString, last_error)]
        #[qproperty(QStringList, names)]
        #[qproperty(QStringList, descriptions)]
        #[qproperty(QStringList, states)]
        #[qproperty(QStringList, creation_times)]
        #[qproperty(QStringList, is_current_flags)]
        type Snapshots = super::SnapshotsRust;

        #[qinvokable]
        fn load_for(self: Pin<&mut Snapshots>, uri: &QString, uuid: &QString);

        #[qinvokable]
        fn reload(self: Pin<&mut Snapshots>);

        #[qinvokable]
        fn create(
            self: Pin<&mut Snapshots>,
            name: &QString,
            description: &QString,
        );

        #[qinvokable]
        fn revert(self: Pin<&mut Snapshots>, name: &QString);

        #[qinvokable]
        fn remove(self: Pin<&mut Snapshots>, name: &QString);
    }
}

use core::pin::Pin;

use cxx_qt_lib::{QList, QString, QStringList};
use krustyvman_backend::{
    error::AppError,
    snapshot::{create_snapshot, delete_snapshot, list_snapshots, revert_snapshot},
    types::CreateSnapshotParams,
};

fn to_qstringlist<I: IntoIterator<Item = String>>(iter: I) -> QStringList {
    let mut list: QList<QString> = QList::default();
    for s in iter {
        list.append(QString::from(&s));
    }
    QStringList::from(&list)
}

fn format_unix_ts(ts: i64) -> String {
    // Human-readable wall-clock time. Keep dep-free: offset-naive UTC
    // via chrono would be nicer, but we already avoid pulling chrono
    // into this crate. Qt's QDateTime would work but would require
    // another cxx-qt-lib import; a simple "epoch+N" string is fine
    // for now and is easy to swap out in the QML delegate.
    format!("{ts}")
}

pub struct SnapshotsRust {
    current_uri: QString,
    current_uuid: QString,
    last_error: QString,
    names: QStringList,
    descriptions: QStringList,
    states: QStringList,
    creation_times: QStringList,
    is_current_flags: QStringList,
}

impl Default for SnapshotsRust {
    fn default() -> Self {
        Self {
            current_uri: QString::default(),
            current_uuid: QString::default(),
            last_error: QString::default(),
            names: QStringList::default(),
            descriptions: QStringList::default(),
            states: QStringList::default(),
            creation_times: QStringList::default(),
            is_current_flags: QStringList::default(),
        }
    }
}

impl qobject::Snapshots {
    /// Bind the singleton to a VM and populate the parallel lists.
    pub fn load_for(mut self: Pin<&mut Self>, uri: &QString, uuid: &QString) {
        self.as_mut().set_current_uri(uri.clone());
        self.as_mut().set_current_uuid(uuid.clone());
        self.reload();
    }

    /// Re-fetch the snapshot list for the currently bound VM.
    pub fn reload(mut self: Pin<&mut Self>) {
        let uri = self.as_ref().current_uri().to_string();
        let uuid = self.as_ref().current_uuid().to_string();
        if uri.is_empty() || uuid.is_empty() {
            return;
        }
        log::debug!("Snapshots::reload uri={uri} uuid={uuid}");

        match list_snapshots(&uri, &uuid) {
            Ok(snaps) => {
                self.as_mut()
                    .set_names(to_qstringlist(snaps.iter().map(|s| s.name.clone())));
                self.as_mut().set_descriptions(to_qstringlist(
                    snaps.iter().map(|s| s.description.clone()),
                ));
                self.as_mut()
                    .set_states(to_qstringlist(snaps.iter().map(|s| s.state.to_string())));
                self.as_mut().set_creation_times(to_qstringlist(
                    snaps.iter().map(|s| format_unix_ts(s.creation_time)),
                ));
                self.as_mut().set_is_current_flags(to_qstringlist(
                    snaps.iter().map(|s| s.is_current.to_string()),
                ));
                self.as_mut().set_last_error(QString::default());
                log::debug!("Snapshots::reload ok ({} snapshots)", snaps.len());
            }
            Err(e) => {
                let msg = format!("list_snapshots: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
            }
        }
    }

    pub fn create(mut self: Pin<&mut Self>, name: &QString, description: &QString) {
        let params = CreateSnapshotParams {
            name: name.to_string(),
            description: description.to_string(),
        };
        self.as_mut().run_action("create_snapshot", |uri, uuid| {
            create_snapshot(uri, uuid, &params)
        });
    }

    pub fn revert(mut self: Pin<&mut Self>, name: &QString) {
        let snap_name = name.to_string();
        self.as_mut().run_action("revert_snapshot", |uri, uuid| {
            revert_snapshot(uri, uuid, &snap_name)
        });
    }

    pub fn remove(mut self: Pin<&mut Self>, name: &QString) {
        let snap_name = name.to_string();
        self.as_mut().run_action("delete_snapshot", |uri, uuid| {
            delete_snapshot(uri, uuid, &snap_name)
        });
    }

    /// Helper for mutating invokables: run the backend fn, surface any
    /// error to lastError, then reload the list so the UI reflects the
    /// new state immediately.
    fn run_action<F>(mut self: Pin<&mut Self>, label: &str, f: F)
    where
        F: FnOnce(&str, &str) -> Result<(), AppError>,
    {
        let uri = self.as_ref().current_uri().to_string();
        let uuid = self.as_ref().current_uuid().to_string();
        if uri.is_empty() || uuid.is_empty() {
            let msg = format!("{label}: no VM selected");
            log::warn!("{msg}");
            self.as_mut().set_last_error(QString::from(&msg));
            return;
        }
        log::info!("Snapshots::{label} uuid={uuid}");
        match f(&uri, &uuid) {
            Ok(()) => {
                self.as_mut().set_last_error(QString::default());
            }
            Err(e) => {
                let msg = format!("{label}: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
            }
        }
        self.reload();
    }
}
