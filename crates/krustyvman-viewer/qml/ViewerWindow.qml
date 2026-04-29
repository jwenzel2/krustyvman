// Qt6 SPICE viewer window.
//
// Shows the SPICE framebuffer via DisplayItem (C++ QQuickPaintedItem).
// Frame data flows directly from the Rust/GLib thread to DisplayItem
// via display_item_post_frame() — no QML involvement for pixel data.
// Input events from DisplayItem are forwarded to ViewerController.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import QtQuick.Window
import io.github.krustyvman.Viewer

ApplicationWindow {
    id: root
    width: 1024
    height: 768
    minimumWidth: 640
    minimumHeight: 480
    visible: true
    title: "Krustyvman Viewer"
    color: "black"

    // --- View options state ---

    property int scaleMode: DisplayItem.ScaleAlways
    property real zoomFactor: 1.0
    property bool autoResizeGuest: false
    // Suppresses the auto-resize feedback while we're resizing the window to
    // match the guest (Resize to VM action).
    property bool suppressAutoResize: false
    // One-shot: when the guest delivers its first frame, size the window to
    // the guest's native resolution so the default view shows the VM 1:1
    // rather than squishing it into the initial 1024×768 placeholder.
    property bool initialResizeDone: false

    readonly property bool isFullscreen: visibility === Window.FullScreen

    onIsFullscreenChanged: display.fullscreenActive = isFullscreen

    // Auto-resize the window to match the guest on first frame, and reset
    // the latch when the session drops so a reconnect re-fits.
    Connections {
        target: display
        function onFrameSizeChanged() {
            if (!root.initialResizeDone
                && !root.isFullscreen
                && display.frameWidth > 0
                && display.frameHeight > 0) {
                root.resizeToGuest();
                root.initialResizeDone = true;
            }
        }
    }
    Connections {
        target: ViewerController
        function onConnectedChanged() {
            if (!ViewerController.connected) {
                root.initialResizeDone = false;
            }
        }
    }

    function toggleFullscreen() {
        if (isFullscreen) {
            visibility = Window.AutomaticVisibility;
        } else {
            visibility = Window.FullScreen;
        }
    }

    function zoomIn() {
        if (scaleMode !== DisplayItem.ScaleNever) return;
        zoomFactor = Math.min(8.0, zoomFactor + 0.1);
        display.zoomFactor = zoomFactor;
    }
    function zoomOut() {
        if (scaleMode !== DisplayItem.ScaleNever) return;
        zoomFactor = Math.max(0.1, zoomFactor - 0.1);
        display.zoomFactor = zoomFactor;
    }
    function zoomNormal() {
        if (scaleMode !== DisplayItem.ScaleNever) return;
        zoomFactor = 1.0;
        display.zoomFactor = 1.0;
    }

    // Don't shrink the window below this — guest text modes (80×25 at
    // 720×400) or early-boot frames at 640×480 otherwise produce a tiny
    // window that's unusable. The scale mode handles upscaling.
    readonly property int minGuestWidth: 1024
    readonly property int minGuestHeight: 768

    function resizeToGuest() {
        if (display.frameWidth <= 0 || display.frameHeight <= 0) {
            return;
        }
        suppressAutoResize = true;
        const chromeH = (header ? header.height : 0) + (menuBar ? menuBar.height : 0);
        // Clamp guest-side dimensions to [min, screen].
        const screen = root.screen;
        const maxW = screen ? screen.desktopAvailableWidth : 1920;
        const maxH = screen ? screen.desktopAvailableHeight - chromeH : 1080;
        const w = Math.max(minGuestWidth, Math.min(maxW, display.frameWidth));
        const h = Math.max(minGuestHeight, Math.min(maxH, display.frameHeight));
        root.width = w;
        root.height = h + chromeH;
        Qt.callLater(function() { suppressAutoResize = false; });
    }

    // Debounced "tell guest to match current window size" when the user
    // enables auto-resize and then drags the window.
    Timer {
        id: autoResizeTimer
        interval: 250
        repeat: false
        onTriggered: {
            if (!root.autoResizeGuest || root.suppressAutoResize) return;
            if (display.width <= 0 || display.height <= 0) return;
            ViewerController.updateGuestResolution(
                Math.round(display.width),
                Math.round(display.height)
            );
        }
    }

    onWidthChanged: if (autoResizeGuest && !suppressAutoResize) autoResizeTimer.restart()
    onHeightChanged: if (autoResizeGuest && !suppressAutoResize) autoResizeTimer.restart()

    menuBar: MenuBar {
        Menu {
            title: "&View"

            MenuItem {
                text: "Fullscreen\tF11"
                checkable: true
                checked: root.isFullscreen
                onTriggered: root.toggleFullscreen()
            }

            MenuSeparator {}

            Menu {
                title: "Scale Display"

                MenuItem {
                    text: "Always"
                    checkable: true
                    checked: root.scaleMode === DisplayItem.ScaleAlways
                    onTriggered: {
                        root.scaleMode = DisplayItem.ScaleAlways;
                        display.scaleMode = DisplayItem.ScaleAlways;
                    }
                }
                MenuItem {
                    text: "Never"
                    checkable: true
                    checked: root.scaleMode === DisplayItem.ScaleNever
                    onTriggered: {
                        root.scaleMode = DisplayItem.ScaleNever;
                        display.scaleMode = DisplayItem.ScaleNever;
                    }
                }
                MenuItem {
                    text: "Only when fullscreen"
                    checkable: true
                    checked: root.scaleMode === DisplayItem.ScaleFullscreenOnly
                    onTriggered: {
                        root.scaleMode = DisplayItem.ScaleFullscreenOnly;
                        display.scaleMode = DisplayItem.ScaleFullscreenOnly;
                    }
                }
            }

            MenuItem {
                text: "Resize to VM"
                enabled: display.frameWidth > 0 && !root.isFullscreen
                onTriggered: root.resizeToGuest()
            }

            MenuItem {
                id: autoResizeItem
                // Requires spice-vdagent in the guest — without it the
                // resize messages are silently dropped by the server, so
                // we grey the option out until the agent handshakes. If
                // the VM's XML lacks the SPICE agent channel, the guest
                // agent can't reach the host at all; explain that
                // specifically instead of saying "install spice-vdagent".
                text: ViewerController.agentConnected
                    ? "Auto resize VM with window"
                    : (ViewerController.agentChannelConfigured
                        ? "Auto resize VM with window (requires spice-vdagent in guest)"
                        : "Auto resize VM with window (VM is missing SPICE agent channel)")
                checkable: true
                checked: root.autoResizeGuest && ViewerController.agentConnected
                enabled: ViewerController.agentConnected
                onTriggered: {
                    root.autoResizeGuest = checked;
                    if (checked) autoResizeTimer.restart();
                }
            }

            // Turn auto-resize off if the agent drops mid-session so the
            // menu item's checked state stays coherent with what we can
            // actually send to the guest.
            Connections {
                target: ViewerController
                function onAgentConnectedChanged() {
                    if (!ViewerController.agentConnected) {
                        root.autoResizeGuest = false;
                        // Clipboard sharing also needs the agent — toggle
                        // it off through the controller so any active
                        // grab is released server-side.
                        if (ViewerController.shareClipboard) {
                            ViewerController.setShareClipboardEnabled(false);
                        }
                    }
                }
            }

            MenuSeparator {}

            MenuItem {
                id: shareClipboardItem
                text: ViewerController.agentConnected
                    ? "Share clipboard with guest"
                    : (ViewerController.agentChannelConfigured
                        ? "Share clipboard with guest (requires spice-vdagent in guest)"
                        : "Share clipboard with guest (VM is missing SPICE agent channel)")
                checkable: true
                checked: ViewerController.shareClipboard && ViewerController.agentConnected
                enabled: ViewerController.agentConnected
                onTriggered: ViewerController.setShareClipboardEnabled(checked)
            }

            MenuSeparator {}

            MenuItem {
                id: zoomInItem
                text: "Zoom In\tCtrl++"
                enabled: root.scaleMode === DisplayItem.ScaleNever
                onTriggered: root.zoomIn()
            }
            MenuItem {
                id: zoomOutItem
                text: "Zoom Out\tCtrl+-"
                enabled: root.scaleMode === DisplayItem.ScaleNever
                onTriggered: root.zoomOut()
            }
            MenuItem {
                id: zoomNormalItem
                text: "Normal Zoom\tCtrl+0"
                enabled: root.scaleMode === DisplayItem.ScaleNever
                onTriggered: root.zoomNormal()
            }

            MenuSeparator {}

            MenuItem {
                text: "Screenshot…"
                onTriggered: screenshotDialog.open()
            }

            MenuItem {
                text: "USB Device Redirection…"
                onTriggered: {
                    ViewerController.refreshUsbDevices();
                    usbDialog.open();
                }
            }
        }

        Menu {
            title: "Send &Key"

            MenuItem {
                text: "Ctrl+Alt+Del"
                onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0xe053")
            }
            MenuItem {
                text: "Ctrl+Alt+Backspace"
                onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x0e")
            }
            MenuSeparator {}
            MenuItem {
                text: "Ctrl+Alt+F1"
                onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x3b")
            }
            MenuItem {
                text: "Ctrl+Alt+F2"
                onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x3c")
            }
            MenuItem {
                text: "Ctrl+Alt+F3"
                onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x3d")
            }
            MenuItem {
                text: "Ctrl+Alt+F4"
                onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x3e")
            }
            MenuItem {
                text: "Ctrl+Alt+F5"
                onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x3f")
            }
            MenuItem {
                text: "Ctrl+Alt+F6"
                onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x40")
            }
            MenuItem {
                text: "Ctrl+Alt+F7"
                onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x41")
            }
            MenuItem {
                text: "Ctrl+Alt+F8"
                onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x42")
            }
            MenuItem {
                text: "Ctrl+Alt+F9"
                onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x43")
            }
            MenuItem {
                text: "Ctrl+Alt+F10"
                onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x44")
            }
            MenuItem {
                text: "Ctrl+Alt+F11"
                onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x57")
            }
            MenuItem {
                text: "Ctrl+Alt+F12"
                onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x58")
            }
            MenuSeparator {}
            MenuItem {
                text: "PrintScreen"
                onTriggered: ViewerController.sendKeyCombo("0xe037")
            }
        }
    }

    header: ToolBar {
        RowLayout {
            anchors.fill: parent
            spacing: 2

            ToolButton {
                icon.name: "media-playback-start"
                ToolTip.text: "Power On"
                ToolTip.visible: hovered
                enabled: !ViewerController.connected
                onClicked: ViewerController.actionPowerOn()
            }
            ToolButton {
                icon.name: "media-playback-pause"
                ToolTip.text: "Pause"
                ToolTip.visible: hovered
                enabled: ViewerController.connected
                onClicked: ViewerController.actionPause()
            }
            ToolButton {
                icon.name: "media-playback-start"
                ToolTip.text: "Resume"
                ToolTip.visible: hovered
                enabled: ViewerController.connected
                onClicked: ViewerController.actionResume()
            }
            ToolSeparator {}
            ToolButton {
                icon.name: "system-shutdown"
                ToolTip.text: "Shutdown"
                ToolTip.visible: hovered
                enabled: ViewerController.connected
                onClicked: ViewerController.actionShutdown()
            }
            ToolButton {
                icon.name: "system-reboot"
                ToolTip.text: "Reboot"
                ToolTip.visible: hovered
                enabled: ViewerController.connected
                onClicked: ViewerController.actionReboot()
            }
            ToolSeparator {}
            ToolButton {
                icon.name: "process-stop"
                ToolTip.text: "Force Stop"
                ToolTip.visible: hovered
                enabled: ViewerController.connected
                onClicked: ViewerController.actionForceStop()
            }
            ToolButton {
                icon.name: "view-refresh"
                ToolTip.text: "Force Reboot"
                ToolTip.visible: hovered
                enabled: ViewerController.connected
                onClicked: ViewerController.actionForceReboot()
            }
            ToolSeparator {}
            ToolButton {
                icon.name: "document-save"
                ToolTip.text: "Snapshot"
                ToolTip.visible: hovered
                enabled: ViewerController.connected
                onClicked: ViewerController.actionSnapshot()
            }
            ToolSeparator {}
            ToolButton {
                icon.name: "view-fullscreen"
                ToolTip.text: "Toggle Fullscreen (F11)"
                ToolTip.visible: hovered
                onClicked: root.toggleFullscreen()
            }
            Item { Layout.fillWidth: true }
            Label {
                text: ViewerController.statusText
                opacity: 0.7
            }
        }
    }

    Component.onCompleted: ViewerController.init()

    DisplayItem {
        id: display
        anchors.fill: parent
        focus: true
        activeFocusOnTab: true

        Component.onCompleted: forceActiveFocus()

        onMousePressed: (x, y, button) => {
            forceActiveFocus();
            ViewerController.sendMousePosition(x, y, button);
            ViewerController.sendMouseButton(button, true);
        }
        onMouseReleased: (x, y, button) => {
            ViewerController.sendMousePosition(x, y, 0);
            ViewerController.sendMouseButton(button, false);
        }
        onMouseMoved: (x, y, buttons) => ViewerController.sendMousePosition(x, y, buttons)
        onMouseWheel: (dx, dy) => ViewerController.sendMouseWheel(dx, dy)
        onKeyPressed: (nativeScanCode) => ViewerController.sendKey(nativeScanCode, true)
        onKeyReleased: (nativeScanCode) => ViewerController.sendKey(nativeScanCode, false)
    }

    // Powered-off / disconnected overlay — sits on top of the display
    // so the DisplayItem remains visible and receives SPICE frames.
    Rectangle {
        anchors.fill: parent
        visible: !ViewerController.connected
        color: "#1a1a2e"

        Column {
            anchors.centerIn: parent
            spacing: 24

            Text {
                text: {
                    switch (ViewerController.statusText) {
                    case "Disconnected":
                        return "Virtual machine is powered off";
                    case "Starting VM\u2026":
                    case "Waiting for SPICE\u2026":
                        return ViewerController.statusText;
                    case "Connecting\u2026":
                        return "Connecting to display\u2026";
                    case "Start failed":
                    case "No SPICE endpoint":
                        return ViewerController.statusText;
                    default:
                        return "Not connected";
                    }
                }
                color: "#cccccc"
                font.pixelSize: 22
                anchors.horizontalCenter: parent.horizontalCenter
            }

            Text {
                visible: ViewerController.statusText === "Disconnected"
                text: "Press the button below or use the toolbar to start this guest."
                color: "#888888"
                font.pixelSize: 13
                anchors.horizontalCenter: parent.horizontalCenter
            }

            Button {
                visible: ViewerController.statusText === "Disconnected"
                         || ViewerController.statusText === "Start failed"
                         || ViewerController.statusText === "No SPICE endpoint"
                text: "  Power On  "
                icon.name: "media-playback-start"
                anchors.horizontalCenter: parent.horizontalCenter
                font.pixelSize: 16
                onClicked: ViewerController.actionPowerOn()
            }

            BusyIndicator {
                visible: ViewerController.statusText === "Connecting\u2026"
                         || ViewerController.statusText === "Starting VM\u2026"
                         || ViewerController.statusText === "Waiting for SPICE\u2026"
                anchors.horizontalCenter: parent.horizontalCenter
                running: visible
            }
        }
    }

    // Esc exits fullscreen when active (captured at window level so the
    // guest still gets Esc in windowed mode).
    Shortcut {
        sequence: "Escape"
        enabled: root.isFullscreen
        onActivated: root.toggleFullscreen()
    }
    Shortcut {
        sequence: "F11"
        onActivated: root.toggleFullscreen()
    }
    Shortcut {
        sequences: ["Ctrl++", "Ctrl+="]
        enabled: root.scaleMode === DisplayItem.ScaleNever
        onActivated: root.zoomIn()
    }
    Shortcut {
        sequence: "Ctrl+-"
        enabled: root.scaleMode === DisplayItem.ScaleNever
        onActivated: root.zoomOut()
    }
    Shortcut {
        sequence: "Ctrl+0"
        enabled: root.scaleMode === DisplayItem.ScaleNever
        onActivated: root.zoomNormal()
    }

    FileDialog {
        id: screenshotDialog
        title: "Save screenshot"
        fileMode: FileDialog.SaveFile
        nameFilters: ["PNG image (*.png)", "JPEG image (*.jpg)"]
        defaultSuffix: "png"
        onAccepted: {
            const path = selectedFile.toString().replace(/^file:\/\//, "");
            const ok = display.saveScreenshot(path);
            if (!ok) {
                console.warn("screenshot save failed:", path);
            }
        }
    }

    Dialog {
        id: usbDialog
        title: "USB Device Redirection"
        modal: true
        anchors.centerIn: parent
        width: Math.min(root.width - 80, 560)
        standardButtons: Dialog.Close

        ColumnLayout {
            anchors.fill: parent
            spacing: 8

            Label {
                text: "Toggle a device to redirect it from the host to the guest."
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                opacity: 0.8
            }

            ListView {
                id: usbList
                Layout.fillWidth: true
                Layout.preferredHeight: 280
                clip: true
                model: ViewerController.usbDeviceDescriptions
                delegate: ItemDelegate {
                    width: usbList.width
                    contentItem: RowLayout {
                        spacing: 12
                        Switch {
                            checked: ViewerController.usbDeviceConnected.length > index
                                && ViewerController.usbDeviceConnected[index] === "1"
                            onToggled: {
                                if (checked) {
                                    ViewerController.connectUsbDevice(index);
                                } else {
                                    ViewerController.disconnectUsbDevice(index);
                                }
                                // Re-query after a short delay so the UI
                                // reflects the async result.
                                refreshDelay.restart();
                            }
                        }
                        Label {
                            Layout.fillWidth: true
                            text: modelData
                            elide: Text.ElideRight
                        }
                    }
                }

                Label {
                    anchors.centerIn: parent
                    visible: usbList.count === 0
                    text: "No USB devices detected."
                    opacity: 0.6
                }
            }

            Button {
                text: "Refresh"
                Layout.alignment: Qt.AlignRight
                onClicked: ViewerController.refreshUsbDevices()
            }
        }

        Timer {
            id: refreshDelay
            interval: 600
            repeat: false
            onTriggered: ViewerController.refreshUsbDevices()
        }
    }
}
