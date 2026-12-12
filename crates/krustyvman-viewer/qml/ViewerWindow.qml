// Qt6 SPICE viewer window.
//
// Shows the SPICE framebuffer via DisplayItem (C++ QQuickPaintedItem).
// Frame data flows directly from the Rust/GLib thread to DisplayItem
// via display_item_post_frame() — no QML involvement for pixel data.
// Input events from DisplayItem are forwarded to ViewerController.
//
// Layout and feature set follow virt-manager's VM console window:
//   File / Virtual Machine / View / Send Key menus, a toolbar with
//   Details · Run · Pause · Shut Down▾ · Snapshots · Fullscreen, an
//   auto-hiding toolbar in fullscreen, keyboard grab (Ctrl+Alt releases),
//   text consoles, USB redirection, screenshots and a password prompt.

import QtCore
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import QtQuick.Window
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Viewer

ApplicationWindow {
    id: root
    width: 1024
    height: 768
    minimumWidth: 640
    minimumHeight: 480
    visible: true
    title: ViewerController.windowTitle
        + (display.keyboardGrabbed ? " (Press Ctrl+Alt to release keyboard)" : "")
    color: Kirigami.Theme.backgroundColor

    // --- View options state (persisted) ---

    property int scaleMode: DisplayItem.ScaleAlways
    property real zoomFactor: 1.0
    property bool autoResizeGuest: false
    // User preference; applied whenever the guest agent is present
    // (virt-manager keeps these options enabled and applies them once
    // spice-vdagent connects).
    property bool shareClipboardPref: false
    property bool showToolbar: true
    property bool grabKeyboard: true
    // Suppresses the auto-resize feedback while we're resizing the window to
    // match the guest (Resize to VM action).
    property bool suppressAutoResize: false
    // One-shot: when the guest delivers its first frame, size the window to
    // the guest's native resolution so the default view shows the VM 1:1
    // rather than squishing it into the initial 1024×768 placeholder.
    property bool initialResizeDone: false

    Settings {
        category: "Console"
        property alias scaleMode: root.scaleMode
        property alias autoResizeGuest: root.autoResizeGuest
        property alias shareClipboard: root.shareClipboardPref
        property alias showToolbar: root.showToolbar
        property alias grabKeyboard: root.grabKeyboard
    }

    readonly property bool isFullscreen: visibility === Window.FullScreen

    // --- Guest agent (spice-vdagent) status ---
    readonly property string agentStatusText: {
        if (ViewerController.agentConnected)
            return "Guest agent connected";
        if (!ViewerController.agentChannelConfigured)
            return "This VM has no SPICE agent channel. Add a \"spicevmc\" channel "
                + "(com.redhat.spice.0) in the VM's details and power-cycle it.";
        return "Guest agent not running. In the guest, install spice-vdagent, make sure "
            + "the spice-vdagentd service is running and log in to a desktop session.";
    }
    readonly property string agentSuffix: ViewerController.agentConnected
        ? ""
        : (ViewerController.agentChannelConfigured
            ? " (requires spice-vdagent running in guest)"
            : " (VM has no SPICE agent channel)")

    // --- Guest state, derived from the libvirt poller ---

    readonly property string vmState: ViewerController.vmState
    readonly property bool hasDomain: ViewerController.vmName.length > 0
    readonly property bool vmRunning: vmState === "running" || vmState === "blocked"
    readonly property bool vmPaused: vmState === "paused"
    readonly property bool vmActive: vmRunning || vmPaused
        || vmState === "shutdown" || vmState === "pmsuspended"
    readonly property bool vmOff: vmState === "shutoff" || vmState === "crashed"
        // Before the first poll lands, init() has already told us the
        // domain isn't running.
        || (vmState === "unknown" && hasDomain
            && ViewerController.statusText === "Disconnected"
            && !ViewerController.connected)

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
            } else {
                display.forceActiveFocus();
            }
        }
        // Agent-dependent preferences stay set across agent drops; apply
        // them whenever spice-vdagent (re)connects.
        function onAgentConnectedChanged() {
            if (ViewerController.agentConnected) {
                if (root.autoResizeGuest) autoResizeTimer.restart();
                if (root.shareClipboardPref) ViewerController.setShareClipboardEnabled(true);
            } else if (ViewerController.shareClipboard) {
                // Release any active clipboard grab server-side.
                ViewerController.setShareClipboardEnabled(false);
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
    }
    function zoomOut() {
        if (scaleMode !== DisplayItem.ScaleNever) return;
        zoomFactor = Math.max(0.1, zoomFactor - 0.1);
    }
    function zoomNormal() {
        if (scaleMode !== DisplayItem.ScaleNever) return;
        zoomFactor = 1.0;
    }

    function takeScreenshot() {
        const stamp = Qt.formatDateTime(new Date(), "yyyy-MM-dd-hh-mm-ss");
        const base = (ViewerController.vmName.length > 0 ? ViewerController.vmName : "Screenshot")
            + "-" + stamp + ".png";
        const pictures = StandardPaths.writableLocation(StandardPaths.PicturesLocation);
        screenshotDialog.currentFolder = pictures;
        screenshotDialog.selectedFile = pictures + "/" + base;
        screenshotDialog.open();
    }

    function openUsbDialog() {
        ViewerController.refreshUsbDevices();
        usbDialog.open();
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
        const chromeH = (header && header.visible ? header.height : 0)
            + (menuBar && menuBar.visible ? menuBar.height : 0);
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
            // spice-gtk only sends monitor configs through the guest agent.
            if (!ViewerController.agentConnected) return;
            if (display.width <= 0 || display.height <= 0) return;
            // The guest works in physical pixels; on a scaled (HiDPI)
            // desktop the item's logical size must be multiplied out.
            const dpr = root.screen ? root.screen.devicePixelRatio : 1;
            ViewerController.updateGuestResolution(
                Math.round(display.width * dpr),
                Math.round(display.height * dpr)
            );
        }
    }

    onWidthChanged: if (autoResizeGuest && !suppressAutoResize) autoResizeTimer.restart()
    onHeightChanged: if (autoResizeGuest && !suppressAutoResize) autoResizeTimer.restart()

    // =====================================================================
    // Actions — shared by the menu bar, the toolbar and the fullscreen bar.
    // =====================================================================

    Kirigami.Action {
        id: runAction
        text: ViewerController.hasManagedSave ? "Restore" : "Power On"
        tooltip: ViewerController.hasManagedSave
            ? "Restore the saved virtual machine"
            : "Power on the virtual machine"
        // Traditional IEC power symbol (⏻) in Breeze.
        icon.name: "system-shutdown"
        enabled: root.hasDomain
            && (!root.vmActive || (!ViewerController.connected && !ViewerController.connecting))
        onTriggered: ViewerController.actionPowerOn()
    }

    Kirigami.Action {
        id: pauseAction
        text: "Pause"
        tooltip: root.vmPaused ? "Resume the virtual machine" : "Pause the virtual machine"
        icon.name: "media-playback-pause"
        checkable: true
        checked: root.vmPaused
        enabled: root.vmRunning || root.vmPaused
        onTriggered: {
            if (root.vmPaused) {
                ViewerController.actionResume();
            } else {
                ViewerController.actionPause();
            }
            // The click toggled `checked`; hand it back to the poller.
            checked = Qt.binding(function() { return root.vmPaused; });
        }
    }

    Kirigami.Action {
        id: rebootAction
        text: "Reboot"
        icon.name: "system-reboot"
        enabled: root.vmRunning
        onTriggered: ViewerController.actionReboot()
    }
    Kirigami.Action {
        id: shutdownAction
        text: "Shut Down"
        icon.name: "system-shutdown"
        enabled: root.vmRunning
        onTriggered: ViewerController.actionShutdown()
    }
    Kirigami.Action {
        id: forceResetAction
        text: "Force Reset"
        icon.name: "view-refresh"
        enabled: root.vmActive
        onTriggered: forceResetPrompt.open()
    }
    Kirigami.Action {
        id: forceOffAction
        text: "Force Off"
        icon.name: "process-stop"
        enabled: root.vmActive
        onTriggered: forceOffPrompt.open()
    }
    Kirigami.Action {
        id: saveAction
        text: "Save"
        icon.name: "document-save"
        enabled: root.vmRunning || root.vmPaused
        onTriggered: ViewerController.actionSave()
    }

    Kirigami.Action {
        id: detailsAction
        text: "Details"
        tooltip: "Show virtual hardware details"
        icon.name: "document-properties"
        enabled: root.hasDomain
        onTriggered: ViewerController.openInManager("details")
    }
    Kirigami.Action {
        id: snapshotsAction
        text: "Snapshots"
        tooltip: "Manage VM snapshots"
        icon.name: "view-list-details"
        enabled: root.hasDomain
        onTriggered: ViewerController.openInManager("snapshots")
    }
    Kirigami.Action {
        id: takeSnapshotAction
        text: "Take Snapshot"
        tooltip: "Create a snapshot of the virtual machine now"
        icon.name: "camera-photo"
        enabled: root.hasDomain
        onTriggered: ViewerController.actionSnapshot()
    }
    Kirigami.Action {
        id: fullscreenAction
        text: root.isFullscreen ? "Leave Fullscreen" : "Fullscreen"
        tooltip: root.isFullscreen ? "Leave fullscreen (F11)" : "Switch to fullscreen view (F11)"
        icon.name: root.isFullscreen ? "view-restore" : "view-fullscreen"
        checkable: true
        checked: root.isFullscreen
        onTriggered: {
            root.toggleFullscreen();
            checked = Qt.binding(function() { return root.isFullscreen; });
        }
    }
    Kirigami.Action {
        id: screenshotAction
        text: "Take Screenshot…"
        icon.name: "spectacle"
        enabled: display.frameWidth > 0 && ViewerController.connected
        onTriggered: root.takeScreenshot()
    }
    Kirigami.Action {
        id: usbAction
        text: "Redirect USB Device…"
        tooltip: "Redirect a host USB device to the guest"
        icon.name: "drive-removable-media-usb"
        enabled: ViewerController.connected
        onTriggered: root.openUsbDialog()
    }

    // Toolbar dropdown mirroring virt-manager's Shut Down button menu.
    Kirigami.Action {
        id: shutdownMenuAction
        text: "Shut Down"
        tooltip: "Shut down the virtual machine"
        icon.name: "media-playback-stop"
        enabled: root.vmActive
        children: [rebootAction, shutdownAction, forceResetAction,
                   forceOffAction, saveAction]
    }
    Kirigami.Action { id: separator1; separator: true }
    Kirigami.Action { id: separator2; separator: true }
    Kirigami.Action { id: separator3; separator: true }

    // Send Key menu, used in three places (menu bar, toolbar, fullscreen
    // bar). Scancodes are PC XT set 1; 0xe0XX are extended keys.
    component SendKeyMenu: Menu {
        title: "Send &Key"
        MenuItem {
            text: "Ctrl+Alt+Backspace"
            onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x0e")
        }
        MenuItem {
            text: "Ctrl+Alt+Delete"
            onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0xe053")
        }
        MenuSeparator {}
        MenuItem { text: "Ctrl+Alt+F1";  onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x3b") }
        MenuItem { text: "Ctrl+Alt+F2";  onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x3c") }
        MenuItem { text: "Ctrl+Alt+F3";  onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x3d") }
        MenuItem { text: "Ctrl+Alt+F4";  onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x3e") }
        MenuItem { text: "Ctrl+Alt+F5";  onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x3f") }
        MenuItem { text: "Ctrl+Alt+F6";  onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x40") }
        MenuItem { text: "Ctrl+Alt+F7";  onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x41") }
        MenuItem { text: "Ctrl+Alt+F8";  onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x42") }
        MenuItem { text: "Ctrl+Alt+F9";  onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x43") }
        MenuItem { text: "Ctrl+Alt+F10"; onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x44") }
        MenuItem { text: "Ctrl+Alt+F11"; onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x57") }
        MenuItem { text: "Ctrl+Alt+F12"; onTriggered: ViewerController.sendKeyCombo("0x1d 0x38 0x58") }
        MenuSeparator {}
        MenuItem {
            text: "PrintScreen"
            onTriggered: ViewerController.sendKeyCombo("0xe037")
        }
    }

    SendKeyMenu { id: toolbarSendKeyMenu }
    SendKeyMenu { id: fullscreenSendKeyMenu }

    // =====================================================================
    // Menu bar
    // =====================================================================

    menuBar: MenuBar {
        visible: !root.isFullscreen

        Menu {
            title: "&File"

            MenuItem {
                text: "View Manager"
                icon.name: "io.github.krustyvman.Krustyvman"
                onTriggered: ViewerController.openInManager("manager")
            }
            MenuSeparator {}
            MenuItem {
                text: "Close"
                icon.name: "window-close"
                onTriggered: root.close()
            }
        }

        Menu {
            title: "Virtual &Machine"

            MenuItem { action: runAction }
            MenuItem { action: pauseAction }
            Menu {
                title: "Shut Down"
                icon.name: "system-shutdown"
                MenuItem { action: rebootAction }
                MenuItem { action: shutdownAction }
                MenuItem { action: forceResetAction }
                MenuItem { action: forceOffAction }
                MenuSeparator {}
                MenuItem { action: saveAction }
            }
            MenuSeparator {}
            MenuItem {
                text: "Clone…"
                icon.name: "edit-copy"
                enabled: root.hasDomain
                onTriggered: ViewerController.openInManager("clone")
            }
            MenuItem {
                text: "Delete…"
                icon.name: "edit-delete"
                enabled: root.hasDomain
                onTriggered: ViewerController.openInManager("delete")
            }
            MenuSeparator {}
            MenuItem { action: takeSnapshotAction }
            MenuItem { action: screenshotAction }
            MenuItem { action: usbAction }
            MenuSeparator {}
            MenuItem {
                text: "Reconnect Console"
                icon.name: "view-refresh"
                enabled: root.hasDomain ? root.vmActive : true
                onTriggered: ViewerController.reconnect()
            }
        }

        Menu {
            title: "&View"

            MenuItem {
                text: "Console"
                icon.name: "video-display"
                checkable: true
                checked: true
                // The console is always this window's view; the other
                // views live in the manager.
                onTriggered: checked = true
            }
            MenuItem { action: detailsAction }
            MenuItem { action: snapshotsAction }

            MenuSeparator {}

            MenuItem {
                text: "Fullscreen\tF11"
                icon.name: "view-fullscreen"
                checkable: true
                checked: root.isFullscreen
                onTriggered: root.toggleFullscreen()
            }

            MenuItem {
                text: "Resize to VM"
                icon.name: "zoom-fit-best"
                enabled: display.frameWidth > 0 && !root.isFullscreen
                onTriggered: root.resizeToGuest()
            }

            Menu {
                title: "Scale Display"
                icon.name: "zoom-fit-page"

                MenuItem {
                    text: "Always"
                    checkable: true
                    checked: root.scaleMode === DisplayItem.ScaleAlways
                    onTriggered: root.scaleMode = DisplayItem.ScaleAlways
                }
                MenuItem {
                    text: "Only When Fullscreen"
                    checkable: true
                    checked: root.scaleMode === DisplayItem.ScaleFullscreenOnly
                    onTriggered: root.scaleMode = DisplayItem.ScaleFullscreenOnly
                }
                MenuItem {
                    text: "Never"
                    checkable: true
                    checked: root.scaleMode === DisplayItem.ScaleNever
                    onTriggered: root.scaleMode = DisplayItem.ScaleNever
                }

                MenuSeparator {}

                MenuItem {
                    // Resizing goes through spice-vdagent in the guest
                    // (spice-gtk refuses to send monitor configs otherwise),
                    // so the option is only usable while the agent is
                    // detected. The saved preference is re-applied
                    // automatically whenever the agent connects.
                    text: "Auto Resize VM with Window" + root.agentSuffix
                    checkable: true
                    enabled: ViewerController.agentConnected
                    checked: root.autoResizeGuest && ViewerController.agentConnected
                    onTriggered: {
                        root.autoResizeGuest = checked;
                        if (checked) autoResizeTimer.restart();
                    }
                }
            }

            Menu {
                title: "Zoom"
                icon.name: "zoom"
                enabled: root.scaleMode === DisplayItem.ScaleNever

                MenuItem {
                    text: "Zoom In\tCtrl++"
                    icon.name: "zoom-in"
                    onTriggered: root.zoomIn()
                }
                MenuItem {
                    text: "Zoom Out\tCtrl+-"
                    icon.name: "zoom-out"
                    onTriggered: root.zoomOut()
                }
                MenuItem {
                    text: "Normal Size\tCtrl+0"
                    icon.name: "zoom-original"
                    onTriggered: root.zoomNormal()
                }
            }

            Menu {
                id: consolesMenu
                title: "Consoles"
                icon.name: "utilities-terminal"

                MenuItem {
                    text: "Graphical Console (SPICE)"
                    checkable: true
                    checked: true
                    onTriggered: checked = true
                }
                MenuSeparator {
                    visible: ViewerController.textConsoleLabels.length > 0
                }
                Instantiator {
                    model: ViewerController.textConsoleLabels
                    delegate: MenuItem {
                        required property int index
                        required property string modelData
                        text: modelData
                        icon.name: "utilities-terminal"
                        onTriggered: ViewerController.openTextConsole(index)
                    }
                    onObjectAdded: (index, object) => consolesMenu.insertItem(index + 2, object)
                    onObjectRemoved: (index, object) => consolesMenu.removeItem(object)
                }
                MenuItem {
                    visible: ViewerController.textConsoleLabels.length === 0
                    height: visible ? implicitHeight : 0
                    text: root.vmActive ? "No text consoles available" : "Text consoles appear while the guest runs"
                    enabled: false
                }
            }

            MenuSeparator {}

            MenuItem {
                text: "Share Clipboard with Guest" + root.agentSuffix
                icon.name: "edit-paste"
                checkable: true
                enabled: ViewerController.agentConnected
                checked: root.shareClipboardPref && ViewerController.agentConnected
                onTriggered: {
                    root.shareClipboardPref = checked;
                    ViewerController.setShareClipboardEnabled(checked);
                }
            }
            MenuItem {
                text: "Grab Keyboard on Click"
                icon.name: "input-keyboard"
                checkable: true
                checked: root.grabKeyboard
                onTriggered: root.grabKeyboard = checked
            }
            MenuItem {
                text: "Show Toolbar"
                checkable: true
                checked: root.showToolbar
                onTriggered: root.showToolbar = checked
            }
        }

        SendKeyMenu {}
    }

    // =====================================================================
    // Toolbar
    // =====================================================================

    header: ToolBar {
        visible: root.showToolbar && !root.isFullscreen

        RowLayout {
            anchors.fill: parent
            spacing: Kirigami.Units.smallSpacing

            Kirigami.ActionToolBar {
                Layout.fillWidth: true
                display: Button.IconOnly
                actions: [
                    detailsAction, separator1,
                    runAction, pauseAction, shutdownMenuAction, separator2,
                    snapshotsAction, takeSnapshotAction, separator3,
                    usbAction, screenshotAction
                ]
            }

            ToolButton {
                icon.name: "input-keyboard"
                text: "Send Key"
                display: AbstractButton.IconOnly
                enabled: ViewerController.connected
                ToolTip.text: "Send key combination"
                ToolTip.visible: hovered
                ToolTip.delay: Kirigami.Units.toolTipDelay
                down: toolbarSendKeyMenu.visible
                onClicked: toolbarSendKeyMenu.popup(this, 0, height)
            }

            ToolButton {
                action: fullscreenAction
                display: AbstractButton.IconOnly
                ToolTip.text: fullscreenAction.tooltip
                ToolTip.visible: hovered
                ToolTip.delay: Kirigami.Units.toolTipDelay
            }

            Kirigami.Separator {
                Layout.fillHeight: true
                Layout.topMargin: Kirigami.Units.smallSpacing
                Layout.bottomMargin: Kirigami.Units.smallSpacing
            }

            Kirigami.Icon {
                visible: ViewerController.connected
                implicitWidth: Kirigami.Units.iconSizes.small
                implicitHeight: implicitWidth
                source: ViewerController.agentConnected ? "dialog-ok-apply" : "dialog-warning"
                color: ViewerController.agentConnected
                    ? Kirigami.Theme.positiveTextColor
                    : Kirigami.Theme.neutralTextColor
                HoverHandler { id: agentHover }
                ToolTip.text: root.agentStatusText
                ToolTip.visible: agentHover.hovered
                ToolTip.delay: Kirigami.Units.toolTipDelay
            }
            Label {
                visible: ViewerController.connected
                text: ViewerController.agentConnected ? "Agent" : "No agent"
                color: Kirigami.Theme.disabledTextColor
            }

            Kirigami.Icon {
                implicitWidth: Kirigami.Units.iconSizes.small
                implicitHeight: implicitWidth
                source: ViewerController.connected ? "network-connect" : "network-disconnect"
                color: ViewerController.connected
                    ? Kirigami.Theme.positiveTextColor
                    : Kirigami.Theme.disabledTextColor
            }
            Label {
                text: root.vmPaused ? "Paused" : ViewerController.statusText
                color: Kirigami.Theme.disabledTextColor
                Layout.rightMargin: Kirigami.Units.smallSpacing
            }
        }
    }

    Component.onCompleted: ViewerController.init()

    // =====================================================================
    // Console
    // =====================================================================

    DisplayItem {
        id: display
        anchors.fill: parent
        focus: true
        activeFocusOnTab: true
        scaleMode: root.scaleMode
        zoomFactor: root.zoomFactor
        grabKeyboardEnabled: root.grabKeyboard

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

    // Status pages — shown over the display whenever there's no live
    // console, so the DisplayItem stays alive and keeps receiving frames.
    Rectangle {
        id: statusPage
        anchors.fill: parent
        visible: !ViewerController.connected
        Kirigami.Theme.colorSet: Kirigami.Theme.View
        Kirigami.Theme.inherit: false
        color: Kirigami.Theme.backgroundColor

        // Swallow clicks so they don't reach the (idle) display underneath.
        MouseArea { anchors.fill: parent }

        Kirigami.LoadingPlaceholder {
            anchors.centerIn: parent
            visible: ViewerController.connecting && !ViewerController.authRequired
            text: {
                switch (ViewerController.statusText) {
                case "Starting VM…":
                    return "Starting virtual machine…";
                case "Waiting for SPICE…":
                    return "Waiting for the graphical console…";
                default:
                    return "Connecting to the graphical console…";
                }
            }
        }

        // Password prompt (virt-manager's authentication page).
        ColumnLayout {
            anchors.centerIn: parent
            width: Math.min(parent.width - Kirigami.Units.gridUnit * 4, Kirigami.Units.gridUnit * 22)
            visible: ViewerController.authRequired
            spacing: Kirigami.Units.largeSpacing

            Kirigami.PlaceholderMessage {
                Layout.fillWidth: true
                icon.name: "dialog-password"
                text: "Authentication required"
                explanation: "The console server rejected the stored password. Enter the SPICE password for this virtual machine to connect."
            }

            Kirigami.FormLayout {
                Layout.alignment: Qt.AlignHCenter

                Kirigami.PasswordField {
                    id: passwordField
                    Kirigami.FormData.label: "Password:"
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 14
                    onAccepted: loginButton.clicked()
                    onVisibleChanged: if (visible) forceActiveFocus()
                }
            }

            Button {
                id: loginButton
                Layout.alignment: Qt.AlignHCenter
                text: "Log In"
                icon.name: "go-next"
                onClicked: {
                    ViewerController.submitPassword(passwordField.text);
                    passwordField.text = "";
                }
            }
        }

        Kirigami.PlaceholderMessage {
            anchors.centerIn: parent
            width: Math.min(parent.width - Kirigami.Units.gridUnit * 4, Kirigami.Units.gridUnit * 26)
            visible: !ViewerController.connecting && !ViewerController.authRequired

            readonly property bool noEndpoint: ViewerController.statusText === "No SPICE endpoint"

            icon.name: {
                if (root.vmState === "crashed") return "dialog-error";
                if (root.vmOff) return "system-shutdown";
                if (noEndpoint) return "video-display";
                return "network-disconnect";
            }
            text: {
                if (root.vmState === "crashed") return "The guest has crashed";
                if (root.vmOff) return "Guest is not running";
                if (noEndpoint) return "No graphical console available";
                if (!root.hasDomain && ViewerController.statusText === "Start failed")
                    return "Start failed";
                return "Console disconnected";
            }
            explanation: {
                if (root.vmOff) {
                    return ViewerController.hasManagedSave
                        ? "The virtual machine's state was saved. Restore it to continue where it left off."
                        : "Power on the virtual machine to use its console.";
                }
                if (noEndpoint) {
                    return ViewerController.textConsoleLabels.length > 0
                        ? "The guest has no SPICE display listening. Its text console is still available."
                        : "The guest has no SPICE display listening. Add a SPICE graphics device in the VM's details.";
                }
                return "The connection to the guest's display was lost.";
            }
            helpfulAction: root.vmOff || !root.hasDomain ? runAction : reconnectAction
        }

        Kirigami.Action {
            id: reconnectAction
            text: "Reconnect"
            icon.name: "view-refresh"
            onTriggered: ViewerController.reconnect()
        }
    }

    // Inline banners over the console: errors and paused state.
    ColumnLayout {
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            margins: Kirigami.Units.largeSpacing
        }
        spacing: Kirigami.Units.smallSpacing

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: ViewerController.lastError.length > 0
            type: Kirigami.MessageType.Error
            text: ViewerController.lastError
            actions: [
                Kirigami.Action {
                    text: "Dismiss"
                    icon.name: "dialog-close"
                    onTriggered: ViewerController.lastError = ""
                }
            ]
        }

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: root.vmPaused && ViewerController.connected
            type: Kirigami.MessageType.Information
            icon.name: "media-playback-pause"
            text: "The virtual machine is paused."
            actions: [
                Kirigami.Action {
                    text: "Resume"
                    icon.name: "media-playback-start"
                    onTriggered: ViewerController.actionResume()
                }
            ]
        }
    }

    // Fullscreen toolbar — slides in when the pointer touches the top edge,
    // like virt-manager's fullscreen controls.
    Item {
        id: fsRevealZone
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: Kirigami.Units.smallSpacing
        visible: root.isFullscreen
        HoverHandler { id: fsEdgeHover }
    }

    ToolBar {
        id: fsToolbar
        readonly property bool shown: root.isFullscreen
            && (fsEdgeHover.hovered || fsBarHover.hovered
                || fullscreenSendKeyMenu.visible || fsHideTimer.running)
        anchors.horizontalCenter: parent.horizontalCenter
        y: shown ? 0 : -height
        visible: root.isFullscreen
        Behavior on y {
            NumberAnimation { duration: Kirigami.Units.shortDuration; easing.type: Easing.OutCubic }
        }

        HoverHandler { id: fsBarHover }

        // Keep the bar up briefly after entering fullscreen so users learn
        // where it lives.
        Timer {
            id: fsHideTimer
            interval: 2500
        }
        Connections {
            target: root
            function onIsFullscreenChanged() {
                if (root.isFullscreen) fsHideTimer.restart();
            }
        }

        RowLayout {
            spacing: Kirigami.Units.smallSpacing

            ToolButton {
                icon.name: "input-keyboard"
                text: "Send Key"
                onClicked: fullscreenSendKeyMenu.popup(this, 0, height)
            }
            ToolButton {
                action: usbAction
                display: AbstractButton.IconOnly
                ToolTip.text: usbAction.tooltip
                ToolTip.visible: hovered
            }
            ToolButton {
                action: pauseAction
                display: AbstractButton.IconOnly
                ToolTip.text: pauseAction.tooltip
                ToolTip.visible: hovered
            }
            Kirigami.Separator { Layout.fillHeight: true }
            ToolButton {
                icon.name: "view-restore"
                text: "Leave Fullscreen"
                onClicked: root.toggleFullscreen()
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

    // =====================================================================
    // Dialogs
    // =====================================================================

    Kirigami.PromptDialog {
        id: forceOffPrompt
        title: "Force off the virtual machine?"
        subtitle: "This immediately powers off \"" + ViewerController.vmName
            + "\" without letting the guest shut down. Unsaved data in the guest will be lost."
        standardButtons: Kirigami.Dialog.Cancel
        customFooterActions: [
            Kirigami.Action {
                text: "Force Off"
                icon.name: "process-stop"
                onTriggered: {
                    ViewerController.actionForceStop();
                    forceOffPrompt.close();
                }
            }
        ]
    }

    Kirigami.PromptDialog {
        id: forceResetPrompt
        title: "Force reset the virtual machine?"
        subtitle: "This immediately resets \"" + ViewerController.vmName
            + "\" like pressing a hardware reset button. Unsaved data in the guest will be lost."
        standardButtons: Kirigami.Dialog.Cancel
        customFooterActions: [
            Kirigami.Action {
                text: "Force Reset"
                icon.name: "view-refresh"
                onTriggered: {
                    ViewerController.actionForceReset();
                    forceResetPrompt.close();
                }
            }
        ]
    }

    FileDialog {
        id: screenshotDialog
        title: "Save Screenshot"
        fileMode: FileDialog.SaveFile
        nameFilters: ["PNG image (*.png)", "JPEG image (*.jpg)"]
        defaultSuffix: "png"
        onAccepted: {
            const path = decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""));
            const ok = display.saveScreenshot(path);
            if (!ok) {
                ViewerController.lastError = "Could not save the screenshot to " + path;
            }
        }
    }

    Kirigami.Dialog {
        id: usbDialog
        title: "USB Device Redirection"
        preferredWidth: Kirigami.Units.gridUnit * 26
        padding: 0
        standardButtons: Kirigami.Dialog.Close
        customFooterActions: [
            Kirigami.Action {
                text: "Refresh"
                icon.name: "view-refresh"
                onTriggered: ViewerController.refreshUsbDevices()
            }
        ]

        ColumnLayout {
            spacing: 0

            Label {
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.largeSpacing
                text: "Select the host USB devices to redirect to the guest."
                wrapMode: Text.WordWrap
                color: Kirigami.Theme.disabledTextColor
            }

            Kirigami.Separator { Layout.fillWidth: true }

            ListView {
                id: usbList
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 14
                clip: true
                model: ViewerController.usbDeviceDescriptions
                delegate: SwitchDelegate {
                    required property int index
                    required property string modelData
                    width: ListView.view.width
                    text: modelData
                    icon.name: "drive-removable-media-usb"
                    checked: ViewerController.usbDeviceConnected.length > index
                        && ViewerController.usbDeviceConnected[index] === "1"
                    onToggled: {
                        if (checked) {
                            ViewerController.connectUsbDevice(index);
                        } else {
                            ViewerController.disconnectUsbDevice(index);
                        }
                        // Re-query after a short delay so the UI reflects
                        // the async result.
                        refreshDelay.restart();
                    }
                }

                Kirigami.PlaceholderMessage {
                    anchors.centerIn: parent
                    width: parent.width - Kirigami.Units.gridUnit * 4
                    visible: usbList.count === 0
                    icon.name: "drive-removable-media-usb"
                    text: "No USB devices detected"
                }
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
