// Phase 1 spike QObject — minimal bridge to validate cxx-qt + qmltyperegistrar.
// Once this builds and runs, every subsequent #[cxx_qt::bridge] in this crate
// (vm_list_model, app_controller, vm_details, etc.) follows the same pattern.

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qproperty(QString, version)]
        type Greeter = super::GreeterRust;

        #[qinvokable]
        fn shout(self: &Greeter, name: &QString) -> QString;
    }
}

use cxx_qt_lib::QString;

pub struct GreeterRust {
    version: QString,
}

impl Default for GreeterRust {
    fn default() -> Self {
        Self {
            version: QString::from(env!("CARGO_PKG_VERSION")),
        }
    }
}

impl qobject::Greeter {
    pub fn shout(&self, name: &QString) -> QString {
        QString::from(&format!("Krustyvman says hi, {name}!"))
    }
}
