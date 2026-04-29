// Phase 3: PoolDetails bridge — per-pool detail page backing QObject.
//
// Exposed as a QML singleton. PoolsPage calls
// `PoolDetails.loadFromUuid(uri, uuid)` and pushes PoolDetailsPage.
// The singleton fetches PoolInfo + XML, fans out into Q_PROPERTYs.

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
        #[qproperty(QString, pool_type)]
        #[qproperty(QString, state)]
        #[qproperty(QString, target_path)]
        #[qproperty(QString, capacity)]
        #[qproperty(QString, allocation)]
        #[qproperty(QString, available)]
        #[qproperty(bool, active)]
        #[qproperty(bool, persistent)]
        #[qproperty(bool, autostart)]
        #[qproperty(QString, last_error)]
        #[qproperty(bool, loaded)]
        type PoolDetails = super::PoolDetailsRust;

        #[qinvokable]
        fn load_from_uuid(self: Pin<&mut PoolDetails>, uri: &QString, uuid: &QString);

        #[qinvokable]
        fn toggle_autostart(self: Pin<&mut PoolDetails>, uri: &QString);

        #[qinvokable]
        fn clear(self: Pin<&mut PoolDetails>);
    }
}

use core::pin::Pin;

use cxx_qt_lib::QString;
use krustyvman_backend::{
    storage::{extract_pool_type_and_path, get_pool_xml, list_all_pools, set_pool_autostart},
    types::format_bytes,
};

pub struct PoolDetailsRust {
    name: QString,
    uuid: QString,
    pool_type: QString,
    state: QString,
    target_path: QString,
    capacity: QString,
    allocation: QString,
    available: QString,
    active: bool,
    persistent: bool,
    autostart: bool,
    last_error: QString,
    loaded: bool,
}

impl Default for PoolDetailsRust {
    fn default() -> Self {
        Self {
            name: QString::default(),
            uuid: QString::default(),
            pool_type: QString::default(),
            state: QString::default(),
            target_path: QString::default(),
            capacity: QString::default(),
            allocation: QString::default(),
            available: QString::default(),
            active: false,
            persistent: false,
            autostart: false,
            last_error: QString::default(),
            loaded: false,
        }
    }
}

impl qobject::PoolDetails {
    pub fn load_from_uuid(mut self: Pin<&mut Self>, uri: &QString, uuid: &QString) {
        let uri_s = uri.to_string();
        let uuid_s = uuid.to_string();
        log::debug!("PoolDetails::load_from_uuid uri={uri_s} uuid={uuid_s}");

        // Find the matching pool in the full list.
        let pools = match list_all_pools(&uri_s) {
            Ok(p) => p,
            Err(e) => {
                let msg = format!("list_all_pools: {e}");
                log::warn!("{msg}");
                self.as_mut().set_last_error(QString::from(&msg));
                return;
            }
        };

        let Some(pool) = pools.iter().find(|p| p.uuid == uuid_s) else {
            self.as_mut()
                .set_last_error(QString::from(&format!("pool {uuid_s} not found")));
            return;
        };

        // Extract type and path from the XML.
        let (pool_type, target_path) = match get_pool_xml(&uri_s, &uuid_s) {
            Ok(xml) => extract_pool_type_and_path(&xml),
            Err(_) => (String::new(), String::new()),
        };

        self.as_mut().set_name(QString::from(&pool.name));
        self.as_mut().set_uuid(QString::from(&pool.uuid));
        self.as_mut().set_pool_type(QString::from(&pool_type));
        self.as_mut()
            .set_state(QString::from(&pool.state.to_string()));
        self.as_mut().set_target_path(QString::from(&target_path));
        self.as_mut()
            .set_capacity(QString::from(&format_bytes(pool.capacity)));
        self.as_mut()
            .set_allocation(QString::from(&format_bytes(pool.allocation)));
        self.as_mut()
            .set_available(QString::from(&format_bytes(pool.available)));
        self.as_mut().set_active(pool.active);
        self.as_mut().set_persistent(pool.persistent);
        self.as_mut().set_autostart(pool.autostart);
        self.as_mut().set_last_error(QString::default());
        self.as_mut().set_loaded(true);
    }

    pub fn toggle_autostart(mut self: Pin<&mut Self>, uri: &QString) {
        let uri_s = uri.to_string();
        let uuid_s = self.as_ref().uuid().to_string();
        let current = *self.as_ref().autostart();
        log::info!("PoolDetails::toggle_autostart uuid={uuid_s} → {}", !current);

        match set_pool_autostart(&uri_s, &uuid_s, !current) {
            Ok(()) => {
                self.as_mut().set_autostart(!current);
                self.as_mut().set_last_error(QString::default());
            }
            Err(e) => {
                self.as_mut()
                    .set_last_error(QString::from(&format!("set_pool_autostart: {e}")));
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
