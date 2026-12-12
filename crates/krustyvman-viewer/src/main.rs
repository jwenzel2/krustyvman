// krustyvman-viewer — Qt6 SPICE console viewer.
//
// Usage:
//   krustyvman-viewer \
//     --host HOST --port PORT \
//     --uri LIBVIRT_URI --uuid VM_UUID \
//     [--password PASS] [--title TITLE]

mod bridge;
mod spice;

unsafe extern "C" {
    fn krustyvman_register_viewer_qml_types();
}

use cxx_qt_lib::{QQmlApplicationEngine, QUrl};
use cxx_qt_lib_extras::QApplication;

struct Args {
    host: Option<String>,
    port: Option<String>,
    password: String,
    title: String,
    uri: String,
    uuid: String,
}

impl Args {
    fn parse() -> Self {
        let raw: Vec<String> = std::env::args().collect();
        let mut host: Option<String> = None;
        let mut port: Option<String> = None;
        let mut password = String::new();
        // Empty means "derive from the domain" ('<name> on QEMU/KVM').
        let mut title = String::new();
        let mut uri = String::new();
        let mut uuid = String::new();

        let mut i = 1;
        while i < raw.len() {
            match raw[i].as_str() {
                "--host" => {
                    i += 1;
                    if i < raw.len() {
                        host = Some(raw[i].clone());
                    }
                }
                "--port" => {
                    i += 1;
                    if i < raw.len() {
                        port = Some(raw[i].clone());
                    }
                }
                "--password" => {
                    i += 1;
                    if i < raw.len() { password = raw[i].clone(); }
                }
                "--title" => {
                    i += 1;
                    if i < raw.len() { title = raw[i].clone(); }
                }
                "--uri" => {
                    i += 1;
                    if i < raw.len() { uri = raw[i].clone(); }
                }
                "--uuid" => {
                    i += 1;
                    if i < raw.len() { uuid = raw[i].clone(); }
                }
                other => eprintln!("krustyvman-viewer: unknown argument: {other}"),
            }
            i += 1;
        }

        Args { host, port, password, title, uri, uuid }
    }
}

fn main() {
    env_logger::Builder::from_env(
        env_logger::Env::default().default_filter_or("info"),
    )
    .init();

    let args = Args::parse();
    log::info!(
        "krustyvman-viewer {} starting: {}:{} uri={} uuid={}",
        env!("CARGO_PKG_VERSION"),
        args.host.as_deref().unwrap_or("<unset>"),
        args.port.as_deref().unwrap_or("<unset>"),
        args.uri,
        args.uuid
    );

    // Pass args to the ViewerController singleton via env vars.
    if let Some(host) = &args.host {
        std::env::set_var("KV_HOST", host);
    } else {
        std::env::remove_var("KV_HOST");
    }
    if let Some(port) = &args.port {
        std::env::set_var("KV_PORT", port);
    } else {
        std::env::remove_var("KV_PORT");
    }
    std::env::set_var("KV_PASSWORD", &args.password);
    std::env::set_var("KV_URI", &args.uri);
    std::env::set_var("KV_UUID", &args.uuid);
    std::env::set_var("KV_TITLE", &args.title);

    let mut app = QApplication::new();
    unsafe {
        krustyvman_register_viewer_qml_types();
    }
    let mut engine = QQmlApplicationEngine::new();

    if let Some(engine) = engine.as_mut() {
        engine.load(&QUrl::from(
            "qrc:/qt/qml/io/github/krustyvman/Viewer/qml/ViewerWindow.qml",
        ));
    }

    if let Some(app) = app.as_mut() {
        app.exec();
    }
}
