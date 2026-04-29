// Phase 3: NetworkDetails bridge — per-network detail page backing QObject.
//
// Exposed as a QML singleton. NetworksPage calls
// `NetworkDetails.loadFromUuid(uri, uuid)` and pushes NetworkDetailsPage.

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
        #[qproperty(QString, name)]
        #[qproperty(QString, uuid)]
        #[qproperty(QString, state)]
        #[qproperty(QString, forward_mode)]
        #[qproperty(QString, bridge_name)]
        #[qproperty(QString, ip_address)]
        #[qproperty(QString, ip_netmask)]
        #[qproperty(QString, dhcp_start)]
        #[qproperty(QString, dhcp_end)]
        #[qproperty(bool, active)]
        #[qproperty(bool, persistent)]
        #[qproperty(bool, autostart)]
        #[qproperty(QString, last_error)]
        #[qproperty(bool, loaded)]
        type NetworkDetails = super::NetworkDetailsRust;

        #[qinvokable]
        fn load_from_uuid(self: Pin<&mut NetworkDetails>, uri: &QString, uuid: &QString);

        #[qinvokable]
        fn toggle_autostart(self: Pin<&mut NetworkDetails>, uri: &QString);

        #[qinvokable]
        fn clear(self: Pin<&mut NetworkDetails>);
    }
}

use core::pin::Pin;

use cxx_qt_lib::QString;
use krustyvman_backend::network::{list_all_networks, set_network_autostart};

pub struct NetworkDetailsRust {
    name: QString,
    uuid: QString,
    state: QString,
    forward_mode: QString,
    bridge_name: QString,
    ip_address: QString,
    ip_netmask: QString,
    dhcp_start: QString,
    dhcp_end: QString,
    active: bool,
    persistent: bool,
    autostart: bool,
    last_error: QString,
    loaded: bool,
}

impl Default for NetworkDetailsRust {
    fn default() -> Self {
        Self {
            name: QString::default(),
            uuid: QString::default(),
            state: QString::default(),
            forward_mode: QString::default(),
            bridge_name: QString::default(),
            ip_address: QString::default(),
            ip_netmask: QString::default(),
            dhcp_start: QString::default(),
            dhcp_end: QString::default(),
            active: false,
            persistent: false,
            autostart: false,
            last_error: QString::default(),
            loaded: false,
        }
    }
}

impl qobject::NetworkDetails {
    pub fn load_from_uuid(mut self: Pin<&mut Self>, uri: &QString, uuid: &QString) {
        let uri_s = uri.to_string();
        let uuid_s = uuid.to_string();
        log::debug!("NetworkDetails::load_from_uuid uri={uri_s} uuid={uuid_s}");

        let nets = match list_all_networks(&uri_s) {
            Ok(n) => n,
            Err(e) => {
                let msg = format!("list_all_networks: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
                return;
            }
        };

        let Some(net) = nets.iter().find(|n| n.uuid == uuid_s) else {
            self.as_mut()
                .set_last_error(QString::from(&format!("network {uuid_s} not found")));
            return;
        };

        self.as_mut().set_name(QString::from(&net.name));
        self.as_mut().set_uuid(QString::from(&net.uuid));
        self.as_mut()
            .set_state(QString::from(&net.state.to_string()));
        self.as_mut()
            .set_forward_mode(QString::from(net.forward_mode.label()));
        self.as_mut()
            .set_bridge_name(QString::from(net.bridge_name.as_deref().unwrap_or("")));
        self.as_mut()
            .set_ip_address(QString::from(net.ip_address.as_deref().unwrap_or("")));
        self.as_mut()
            .set_ip_netmask(QString::from(net.ip_netmask.as_deref().unwrap_or("")));
        self.as_mut()
            .set_dhcp_start(QString::from(net.dhcp_start.as_deref().unwrap_or("")));
        self.as_mut()
            .set_dhcp_end(QString::from(net.dhcp_end.as_deref().unwrap_or("")));
        self.as_mut().set_active(net.active);
        self.as_mut().set_persistent(net.persistent);
        self.as_mut().set_autostart(net.autostart);
        self.as_mut().set_last_error(QString::default());
        self.as_mut().set_loaded(true);
    }

    pub fn toggle_autostart(mut self: Pin<&mut Self>, uri: &QString) {
        let uri_s = uri.to_string();
        let uuid_s = self.as_ref().uuid().to_string();
        let current = *self.as_ref().autostart();
        log::info!(
            "NetworkDetails::toggle_autostart uuid={uuid_s} → {}",
            !current
        );

        match set_network_autostart(&uri_s, &uuid_s, !current) {
            Ok(()) => {
                self.as_mut().set_autostart(!current);
                self.as_mut().set_last_error(QString::default());
            }
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("set_network_autostart: {e}")));
            }
        }
    }

    pub fn clear(mut self: Pin<&mut Self>) {
        self.as_mut().set_name(QString::default());
        self.as_mut().set_uuid(QString::default());
        self.as_mut().set_loaded(false);
        self.as_mut().set_last_error(QString::default());
    }
}
