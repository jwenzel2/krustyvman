// Build script for the Qt6 SPICE viewer.
//
// Probes spice-client-glib-2.0 and glib-2.0 via pkg-config, then uses
// cxx-qt-build to compile the C++ DisplayItem (QQuickPaintedItem subclass)
// and wire up the QML module.

use cxx_qt_build::{CxxQtBuilder, QmlModule};

fn main() {
    // Probe native SPICE + GLib libraries.
    pkg_config::Config::new()
        .atleast_version("0.40")
        .probe("spice-client-glib-2.0")
        .expect("spice-client-glib-2.0 not found via pkg-config");
    pkg_config::probe_library("glib-2.0").expect("glib-2.0 not found");
    pkg_config::probe_library("gobject-2.0").expect("gobject-2.0 not found");

    CxxQtBuilder::new()
        .qt_module("Core")
        .qt_module("Gui")
        .qt_module("Qml")
        .qt_module("Quick")
        .qt_module("QuickControls2")
        .qt_module("Widgets")
        // DisplayItem: QQuickPaintedItem subclass for framebuffer blit.
        // ClipboardBridge: host↔guest clipboard relay QObject.
        // qobject_header runs moc on the header; cc_builder compiles the .cpp.
        .qobject_header("cpp/DisplayItem.h")
        .qobject_header("cpp/ClipboardBridge.h")
        .cc_builder(|cc| {
            cc.file("cpp/DisplayItem.cpp");
            cc.file("cpp/ClipboardBridge.cpp");
            cc.file("cpp/ViewerQml.cpp");
            cc.include("cpp");
        })
        .qml_module(QmlModule::<&str, &str> {
            uri: "io.github.krustyvman.Viewer",
            rust_files: &["src/bridge/viewer_controller.rs"],
            qml_files: &["qml/ViewerWindow.qml"],
            qrc_files: &["../../icon.png"],
            ..Default::default()
        })
        .build();
}
