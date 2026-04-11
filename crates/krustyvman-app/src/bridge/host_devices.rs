// Phase 2 slice 9: HostDevices bridge — PCI + USB device lists.
//
// Exposed as a QML singleton used by the "Add host device" dialog.
// Call `HostDevices.refresh()` to re-scan /sys (via krustyvman-backend's
// nodedev); the parallel QStringLists are then bindable in QML.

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
        #[qproperty(QStringList, pci_names)]
        #[qproperty(QStringList, pci_subtitles)]
        #[qproperty(QStringList, pci_addresses)]
        #[qproperty(QStringList, usb_names)]
        #[qproperty(QStringList, usb_subtitles)]
        #[qproperty(QStringList, usb_addresses)]
        type HostDevices = super::HostDevicesRust;

        #[qinvokable]
        fn refresh(self: Pin<&mut HostDevices>);
    }
}

use core::pin::Pin;

use cxx_qt_lib::{QList, QString, QStringList};
use krustyvman_backend::nodedev::{list_pci_devices, list_usb_devices};

fn to_qstringlist<I: IntoIterator<Item = String>>(iter: I) -> QStringList {
    let mut list: QList<QString> = QList::default();
    for s in iter {
        list.append(QString::from(&s));
    }
    QStringList::from(&list)
}

pub struct HostDevicesRust {
    pci_names: QStringList,
    pci_subtitles: QStringList,
    pci_addresses: QStringList,
    usb_names: QStringList,
    usb_subtitles: QStringList,
    usb_addresses: QStringList,
}

impl Default for HostDevicesRust {
    fn default() -> Self {
        Self {
            pci_names: QStringList::default(),
            pci_subtitles: QStringList::default(),
            pci_addresses: QStringList::default(),
            usb_names: QStringList::default(),
            usb_subtitles: QStringList::default(),
            usb_addresses: QStringList::default(),
        }
    }
}

impl qobject::HostDevices {
    /// Re-scan host PCI + USB devices and repopulate the lists.
    pub fn refresh(mut self: Pin<&mut Self>) {
        let pci = list_pci_devices();
        let usb = list_usb_devices();
        log::debug!("HostDevices::refresh pci={} usb={}", pci.len(), usb.len());

        self.as_mut()
            .set_pci_names(to_qstringlist(pci.iter().map(|d| d.display_name.clone())));
        self.as_mut().set_pci_subtitles(to_qstringlist(
            pci.iter().map(|d| d.display_subtitle()),
        ));
        self.as_mut()
            .set_pci_addresses(to_qstringlist(pci.iter().map(|d| d.address_key())));

        self.as_mut()
            .set_usb_names(to_qstringlist(usb.iter().map(|d| d.display_name.clone())));
        self.as_mut().set_usb_subtitles(to_qstringlist(
            usb.iter().map(|d| d.display_subtitle()),
        ));
        self.as_mut()
            .set_usb_addresses(to_qstringlist(usb.iter().map(|d| d.address_key())));
    }
}
