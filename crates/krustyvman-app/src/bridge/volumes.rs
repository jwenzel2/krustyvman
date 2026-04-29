// Phase 2 slice: Volumes bridge — per-pool volume listing.
//
// Exposed as a QML singleton used by the storage volume picker dialog
// (and any other dialog that needs to pick an existing volume). QML
// calls `Volumes.loadFor(uri, pool_uuid)` before showing the picker;
// the parallel QStringLists are then bindable in QML.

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
        #[qproperty(QStringList, names)]
        #[qproperty(QStringList, paths)]
        #[qproperty(QStringList, kinds)]
        #[qproperty(QStringList, subtitles)]
        #[qproperty(QString, last_error)]
        type Volumes = super::VolumesRust;

        #[qinvokable]
        fn load_for(self: Pin<&mut Volumes>, uri: &QString, pool_uuid: &QString);

        #[qinvokable]
        fn clear(self: Pin<&mut Volumes>);
    }
}

use core::pin::Pin;

use cxx_qt_lib::{QList, QString, QStringList};
use krustyvman_backend::{storage::list_pool_volumes, types::format_bytes};

fn to_qstringlist<I: IntoIterator<Item = String>>(iter: I) -> QStringList {
    let mut list: QList<QString> = QList::default();
    for s in iter {
        list.append(QString::from(&s));
    }
    QStringList::from(&list)
}

pub struct VolumesRust {
    names: QStringList,
    paths: QStringList,
    kinds: QStringList,
    subtitles: QStringList,
    last_error: QString,
}

impl Default for VolumesRust {
    fn default() -> Self {
        Self {
            names: QStringList::default(),
            paths: QStringList::default(),
            kinds: QStringList::default(),
            subtitles: QStringList::default(),
            last_error: QString::default(),
        }
    }
}

impl qobject::Volumes {
    pub fn load_for(mut self: Pin<&mut Self>, uri: &QString, pool_uuid: &QString) {
        let uri_s = uri.to_string();
        let pool_s = pool_uuid.to_string();
        log::debug!("Volumes::load_for uri={uri_s} pool={pool_s}");

        if pool_s.is_empty() {
            self.as_mut().clear();
            return;
        }

        match list_pool_volumes(&uri_s, &pool_s) {
            Ok(vols) => {
                self.as_mut()
                    .set_names(to_qstringlist(vols.iter().map(|v| v.name.clone())));
                self.as_mut()
                    .set_paths(to_qstringlist(vols.iter().map(|v| v.path.clone())));
                self.as_mut()
                    .set_kinds(to_qstringlist(vols.iter().map(|v| v.kind.to_string())));
                self.as_mut().set_subtitles(to_qstringlist(vols.iter().map(
                    |v| format!(
                        "{} • {} used of {}",
                        v.kind,
                        format_bytes(v.allocation),
                        format_bytes(v.capacity)
                    ),
                )));
                self.as_mut().set_last_error(QString::default());
            }
            Err(e) => {
                let msg = format!("list_pool_volumes: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
                self.as_mut().set_names(QStringList::default());
                self.as_mut().set_paths(QStringList::default());
                self.as_mut().set_kinds(QStringList::default());
                self.as_mut().set_subtitles(QStringList::default());
            }
        }
    }

    pub fn clear(mut self: Pin<&mut Self>) {
        self.as_mut().set_names(QStringList::default());
        self.as_mut().set_paths(QStringList::default());
        self.as_mut().set_kinds(QStringList::default());
        self.as_mut().set_subtitles(QStringList::default());
        self.as_mut().set_last_error(QString::default());
    }
}
