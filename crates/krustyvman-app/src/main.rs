mod bridge;

// Krustyvman Qt6/Kirigami front-end.
//
// A QApplication + QQmlApplicationEngine that loads the root QML file.
// Rust QObjects are exposed to QML via cxx-qt.
//
// Usage:
//   krustyvman [--show manager|details|snapshots|clone|delete]
//              [--uri LIBVIRT_URI] [--uuid VM_UUID]
//
// The manager is single-instance: a second launch (including the console
// viewer's "Details…", "Snapshots…", "Clone…", "Delete…" and "View
// Manager" actions) hands its request to the running window and exits.

unsafe extern "C" {
    fn krustyvman_set_app_icon();
    fn krustyvman_setup_kde_platform();
}

use bridge::app_instance;
use cxx_qt_lib::{QString, QUrl, QQmlApplicationEngine};
use cxx_qt_lib_extras::QApplication;

struct Args {
    show: Option<String>,
    uri: String,
    uuid: String,
}

impl Args {
    fn parse() -> Self {
        let raw: Vec<String> = std::env::args().collect();
        let mut args = Args { show: None, uri: String::new(), uuid: String::new() };
        let mut i = 1;
        while i < raw.len() {
            let value = raw.get(i + 1).cloned();
            match raw[i].as_str() {
                "--show" => {
                    args.show = value;
                    i += 1;
                }
                "--uri" => {
                    args.uri = value.unwrap_or_default();
                    i += 1;
                }
                "--uuid" => {
                    args.uuid = value.unwrap_or_default();
                    i += 1;
                }
                other => eprintln!("krustyvman: unknown argument: {other}"),
            }
            i += 1;
        }
        args
    }
}

fn main() {
    env_logger::Builder::from_env(
        env_logger::Env::default().default_filter_or("info"),
    )
    .init();

    let args = Args::parse();
    let request = app_instance::encode_request(
        args.show.as_deref().unwrap_or("manager"),
        &args.uri,
        &args.uuid,
    );
    if app_instance::forward_to_running_instance(&request) {
        log::info!("Krustyvman is already running; handed over the request");
        return;
    }
    if args.show.is_some() || !args.uuid.is_empty() {
        std::env::set_var(app_instance::INITIAL_REQUEST_ENV, request.trim_end());
    }

    // QApplication (not just QGuiApplication) gives us QtWidgets
    // interoperability, which the org.kde.desktop Qt Quick style needs to
    // draw through the native QStyle.
    let mut app = QApplication::new();

    if let Some(mut app_pin) = app.as_mut() {
        app_pin
            .as_mut()
            .set_application_name(&QString::from("krustyvman"));
        app_pin
            .as_mut()
            .set_organization_name(&QString::from("Krustyvman"));
        app_pin
            .as_mut()
            .set_organization_domain(&QString::from("io.github.krustyvman"));
        unsafe {
            krustyvman_setup_kde_platform();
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
