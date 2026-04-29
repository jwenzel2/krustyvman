mod bridge;

// Krustyvman Qt6/Kirigami front-end — Phase 1 build pipeline spike.
//
// This is a minimal QApplication + QQmlApplicationEngine that loads the
// root QML file. Successful build proves that the cxx-qt-build → qmake6 → moc
// → rcc → cargo pipeline works end-to-end against the system Qt 6.11 and
// that Rust QObjects exposed via cxx-qt are reachable from QML.

unsafe extern "C" {
    fn krustyvman_set_app_icon();
}

use cxx_qt_lib::{QString, QUrl, QQmlApplicationEngine};
use cxx_qt_lib_extras::QApplication;

fn main() {
    env_logger::Builder::from_env(
        env_logger::Env::default().default_filter_or("info"),
    )
    .init();

    // QApplication (not just QGuiApplication) gives us QtWidgets
    // interoperability with Kirigami's native-style desktop fallback.
    let mut app = QApplication::new();

    if let Some(mut app_pin) = app.as_mut() {
        app_pin
            .as_mut()
            .set_application_name(&QString::from("Krustyvman"));
        app_pin
            .as_mut()
            .set_organization_name(&QString::from("Krustyvman"));
        app_pin
            .as_mut()
            .set_organization_domain(&QString::from("io.github.krustyvman"));
        unsafe {
            krustyvman_set_app_icon();
        }
    }

    let mut engine = QQmlApplicationEngine::new();
    if let Some(engine) = engine.as_mut() {
        engine.load(&QUrl::from(
            "qrc:/qt/qml/io/github/krustyvman/Krustyvman/qml/Main.qml",
        ));
    }

    if let Some(app) = app.as_mut() {
        app.exec();
    }
}
