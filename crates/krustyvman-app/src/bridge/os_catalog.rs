// Phase 2 slice 9: OsCatalog bridge — libosinfo OS picker data.
//
// Exposed as a QML singleton used by the Create VM dialog. Call
// `OsCatalog.reload()` to run `osinfo-query os --fields=...` and
// populate the parallel QStringLists. Missing osinfo-query is not
// an error — the lists just stay empty and the dialog falls back
// to a free-text field.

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
        #[qproperty(QStringList, short_ids)]
        #[qproperty(QStringList, names)]
        #[qproperty(QStringList, ids)]
        type OsCatalog = super::OsCatalogRust;

        #[qinvokable]
        fn reload(self: Pin<&mut OsCatalog>);

        /// Resolve an OS URI to its human-readable name, or return the
        /// URI unchanged if the catalog has no matching entry.
        #[qinvokable]
        fn lookup_name(self: &OsCatalog, uri: &QString) -> QString;
    }
}

use core::pin::Pin;

use cxx_qt_lib::{QList, QString, QStringList};
use krustyvman_backend::osinfo::load_os_list;

fn to_qstringlist<I: IntoIterator<Item = String>>(iter: I) -> QStringList {
    let mut list: QList<QString> = QList::default();
    for s in iter {
        list.append(QString::from(&s));
    }
    QStringList::from(&list)
}

pub struct OsCatalogRust {
    short_ids: QStringList,
    names: QStringList,
    ids: QStringList,
}

impl Default for OsCatalogRust {
    fn default() -> Self {
        Self {
            short_ids: QStringList::default(),
            names: QStringList::default(),
            ids: QStringList::default(),
        }
    }
}

impl qobject::OsCatalog {
    pub fn reload(mut self: Pin<&mut Self>) {
        let entries = load_os_list();
        log::debug!("OsCatalog::reload ({} entries)", entries.len());
        self.as_mut()
            .set_short_ids(to_qstringlist(entries.iter().map(|e| e.short_id.clone())));
        self.as_mut()
            .set_names(to_qstringlist(entries.iter().map(|e| e.name.clone())));
        self.as_mut()
            .set_ids(to_qstringlist(entries.iter().map(|e| e.id.clone())));
    }

    pub fn lookup_name(&self, uri: &QString) -> QString {
        let uri_s = uri.to_string();
        match krustyvman_backend::osinfo::lookup_os_name_by_uri(&uri_s) {
            Some(name) => QString::from(&name),
            None => uri.clone(),
        }
    }
}
