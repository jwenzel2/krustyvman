// Phase 2 slice 5: HostInfo bridge — hypervisor + host identity singleton.
//
// Exposed as a QML singleton so the Host page can bind scalar fields
// directly. Call `HostInfo.reload(uri)` after a connection switch; the
// backing struct is small and the libvirt calls are synchronous, so
// there is no polling — reload is manual.

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        #[qproperty(QString, hostname)]
        #[qproperty(QString, uri)]
        #[qproperty(QString, libvirt_version)]
        #[qproperty(QString, hypervisor_version)]
        #[qproperty(QString, cpu_model)]
        #[qproperty(u32, cpu_cores)]
        #[qproperty(u32, cpu_threads)]
        #[qproperty(u32, cpu_mhz)]
        #[qproperty(u32, cpu_sockets)]
        #[qproperty(u32, cpu_nodes)]
        #[qproperty(u64, memory_kib)]
        #[qproperty(QString, last_error)]
        #[qproperty(bool, loaded)]
        type HostInfo = super::HostInfoRust;

        #[qinvokable]
        fn reload(self: Pin<&mut HostInfo>, uri: &QString);
    }
}

use core::pin::Pin;

use cxx_qt_lib::QString;
use krustyvman_backend::connection::get_host_info;

pub struct HostInfoRust {
    hostname: QString,
    uri: QString,
    libvirt_version: QString,
    hypervisor_version: QString,
    cpu_model: QString,
    cpu_cores: u32,
    cpu_threads: u32,
    cpu_mhz: u32,
    cpu_sockets: u32,
    cpu_nodes: u32,
    memory_kib: u64,
    last_error: QString,
    loaded: bool,
}

impl Default for HostInfoRust {
    fn default() -> Self {
        Self {
            hostname: QString::default(),
            uri: QString::default(),
            libvirt_version: QString::default(),
            hypervisor_version: QString::default(),
            cpu_model: QString::default(),
            cpu_cores: 0,
            cpu_threads: 0,
            cpu_mhz: 0,
            cpu_sockets: 0,
            cpu_nodes: 0,
            memory_kib: 0,
            last_error: QString::default(),
            loaded: false,
        }
    }
}

impl qobject::HostInfo {
    /// Fetch host info for `uri` and fan it out to the individual
    /// Q_PROPERTYs. On failure every field is left at its prior value and
    /// `lastError` is set.
    pub fn reload(mut self: Pin<&mut Self>, uri: &QString) {
        let uri_s = uri.to_string();
        log::debug!("HostInfo::reload uri={uri_s}");

        let info = match get_host_info(&uri_s) {
            Ok(i) => i,
            Err(e) => {
                let msg = format!("get_host_info: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
                return;
            }
        };

        self.as_mut().set_hostname(QString::from(&info.hostname));
        self.as_mut().set_uri(QString::from(&info.uri));
        self.as_mut()
            .set_libvirt_version(QString::from(&info.libvirt_version));
        self.as_mut()
            .set_hypervisor_version(QString::from(&info.hypervisor_version));
        self.as_mut().set_cpu_model(QString::from(&info.cpu_model));
        self.as_mut().set_cpu_cores(info.cpu_cores);
        self.as_mut().set_cpu_threads(info.cpu_threads);
        self.as_mut().set_cpu_mhz(info.cpu_mhz);
        self.as_mut().set_cpu_sockets(info.cpu_sockets);
        self.as_mut().set_cpu_nodes(info.cpu_nodes);
        self.as_mut().set_memory_kib(info.memory_kib);
        self.as_mut().set_last_error(QString::default());
        self.as_mut().set_loaded(true);
        log::debug!(
            "HostInfo::reload ok host={} cpu={} cores={} mem_kib={}",
            info.hostname,
            info.cpu_model,
            info.cpu_cores,
            info.memory_kib
        );
    }
}
