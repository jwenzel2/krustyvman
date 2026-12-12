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
        .qt_module("Charts")
        .cc_builder(|cc| {
            cc.file("cpp/AppIcon.cpp");
            cc.include("cpp");
        })
        // Register a QML module so QML files can `import io.github.krustyvman.Krustyvman`
        // and resolve any QObjects we expose from Rust.
        .qml_module(QmlModule::<&str, &str> {
            uri: "io.github.krustyvman.Krustyvman",
            rust_files: &[
                "src/bridge/app_controller.rs",
                "src/bridge/app_instance.rs",
                "src/bridge/backup_controller.rs",
                "src/bridge/convert_controller.rs",
                "src/bridge/storage_controller.rs",
                "src/bridge/host_devices.rs",
                "src/bridge/host_info.rs",
                "src/bridge/network_details.rs",
                "src/bridge/os_catalog.rs",
                "src/bridge/pool_details.rs",
                "src/bridge/perf_series.rs",
                "src/bridge/snapshots.rs",
                "src/bridge/vm_details.rs",
                "src/bridge/volumes.rs",
            ],
            qml_files: &[
                "qml/Main.qml",
                "qml/VmDetailsPage.qml",
                "qml/HostPage.qml",
                "qml/VmSnapshotsPage.qml",
                "qml/VmPerformancePage.qml",
                "qml/CreateVmDialog.qml",
                "qml/PoolsPage.qml",
                "qml/NetworksPage.qml",
                "qml/VmXmlEditorPage.qml",
                "qml/CreatePoolDialog.qml",
                "qml/CreateNetworkDialog.qml",
                "qml/AddDiskDialog.qml",
                "qml/AddNetworkDialog.qml",
                "qml/BackupVmDialog.qml",
                "qml/RestoreVmDialog.qml",
                "qml/RenameVmDialog.qml",
                "qml/CloneVmDialog.qml",
                "qml/DeleteVmDialog.qml",
                "qml/ConvertVmDialog.qml",
                "qml/ChangeNetworkSourceDialog.qml",
                "qml/AddHostDeviceDialog.qml",
                "qml/UploadVolumeDialog.qml",
                "qml/CreateVolumeDialog.qml",
                "qml/CreateSnapshotDialog.qml",
                "qml/StorageVolumePickerDialog.qml",
                "qml/NetworkDetailsPage.qml",
                "qml/PoolDetailsPage.qml",
                "qml/VmConfigDialog.qml",
                "qml/MetricTile.qml",
                "qml/SectionPanel.qml",
                "qml/StatusBadge.qml",
            ],
            qrc_files: &["../../icon.png"],
            ..Default::default()
        })
        .build();
}
