// Build script for the Qt6/Kirigami front-end.
//
// CXX-Qt drives the entire Qt6 link step (moc, rcc, qmltyperegistrar) via
// `qmake6` discovery. Kirigami / KF6 are *not* linked here — they are loaded
// at runtime by the QML engine from /usr/lib/qt6/qml/org/kde/kirigami/, so
// the binary only needs Qt6 itself + the cxx-qt-generated bridge code.

use cxx_qt_build::{CxxQtBuilder, QmlModule};

fn main() {
    CxxQtBuilder::new()
        // Link the Qt modules we need at the C++ level.
        .qt_module("Core")
        .qt_module("Gui")
        .qt_module("Qml")
        .qt_module("Quick")
        .qt_module("QuickControls2")
        // Register a QML module so QML files can `import io.github.krustyvman.Krustyvman`
        // and resolve any QObjects we expose from Rust.
        .qml_module(QmlModule::<&str, &str> {
            uri: "io.github.krustyvman.Krustyvman",
            rust_files: &[
                "src/bridge/app_controller.rs",
                "src/bridge/backup_controller.rs",
                "src/bridge/host_devices.rs",
                "src/bridge/host_info.rs",
                "src/bridge/os_catalog.rs",
                "src/bridge/perf_series.rs",
                "src/bridge/snapshots.rs",
                "src/bridge/vm_details.rs",
            ],
            qml_files: &[
                "qml/Main.qml",
                "qml/VmDetailsPage.qml",
            ],
            ..Default::default()
        })
        .build();
}
