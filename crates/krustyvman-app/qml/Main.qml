import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.ApplicationWindow {
    id: root
    title: "Virtual Machines"
    width: 1280
    height: 820
    minimumWidth: Kirigami.Units.gridUnit * 30
    minimumHeight: Kirigami.Units.gridUnit * 20

    readonly property int totalVmCount: AppController.vmNames.length
    readonly property int runningVmCount: countVmStates(["Running"])
    readonly property int pausedVmCount: countVmStates(["Paused"])
    readonly property int offlineVmCount: Math.max(0, totalVmCount - runningVmCount - pausedVmCount)
    property string currentStateFilter: "All states"
    property string currentSearch: ""

    // Indices into AppController.vm* that pass the search + state filter.
    readonly property var visibleVmIndices: {
        const names = AppController.vmNames;
        const subtitles = AppController.vmSubtitles;
        const states = AppController.vmStates;
        const out = [];
        for (let index = 0; index < names.length; ++index) {
            if (vmMatchesFilter(names[index], subtitles[index], states[index])) {
                out.push(index);
            }
        }
        return out;
    }

    function countVmStates(states) {
        let total = 0;
        for (let index = 0; index < AppController.vmStates.length; ++index) {
            if (states.indexOf(AppController.vmStates[index]) >= 0) {
                total += 1;
            }
        }
        return total;
    }

    function vmTone(state) {
        switch (state) {
        case "Running":
            return "positive";
        case "Paused":
            return "warning";
        case "Crashed":
            return "negative";
        default:
            return "muted";
        }
    }

    function toneColor(tone) {
        switch (tone) {
        case "positive":
            return Kirigami.Theme.positiveTextColor;
        case "warning":
            return Kirigami.Theme.neutralTextColor;
        case "negative":
            return Kirigami.Theme.negativeTextColor;
        case "active":
            return Kirigami.Theme.highlightColor;
        default:
            return Kirigami.Theme.disabledTextColor;
        }
    }

    function vmMatchesFilter(name, subtitle, state) {
        const stateMatches = currentStateFilter === "All states" || currentStateFilter === state;
        if (!stateMatches) {
            return false;
        }

        if (currentSearch.length === 0) {
            return true;
        }

        const haystack = (name + " " + subtitle + " " + state).toLowerCase();
        return haystack.indexOf(currentSearch) >= 0;
    }

    function filteredVmCount() {
        return visibleVmIndices.length;
    }

    function showTopLevelPage(pageTarget, beforeShow) {
        if (beforeShow) {
            beforeShow();
        }
        root.pageStack.clear();
        root.pageStack.push(pageTarget);
    }

    function openVmDetails(uuid) {
        VmDetails.loadFromUuid(AppController.currentUri, uuid);
        return root.pageStack.push("qrc:/qt/qml/io/github/krustyvman/Krustyvman/qml/VmDetailsPage.qml");
    }

    // Requests from the console viewer / a second launch (see AppInstance).
    function handleActivation(view, uri, uuid) {
        if (uri.length > 0 && uri !== AppController.currentUri) {
            AppController.setUri(uri);
        }
        if (root.visibility === Window.Minimized || !root.visible) {
            root.showNormal();
        }
        root.raise();
        root.requestActivate();

        if (uuid.length === 0 || view === "manager") {
            return;
        }

        root.showTopLevelPage(overviewPageComponent);
        const page = root.openVmDetails(uuid);
        switch (view) {
        case "snapshots":
            Snapshots.loadFor(AppController.currentUri, uuid);
            root.pageStack.push("qrc:/qt/qml/io/github/krustyvman/Krustyvman/qml/VmSnapshotsPage.qml");
            break;
        case "clone":
            if (page) page.openCloneDialog();
            break;
        case "delete":
            if (page) page.openDeleteDialog();
            break;
        default:
            break;
        }
    }

    Connections {
        target: AppInstance
        function onActivationRequested(view, uri, uuid) {
            root.handleActivation(view, uri, uuid);
        }
    }

    Component.onCompleted: {
        AppController.refresh();
        AppController.startPolling();
        AppInstance.listen();
    }

    globalDrawer: Kirigami.GlobalDrawer {
        title: "Krustyvman"
        titleIcon: "qrc:/qt/qml/io/github/krustyvman/Krustyvman/icon.png"
        isMenu: false
        modal: false
        collapsible: true

        topContent: ColumnLayout {
            spacing: Kirigami.Units.smallSpacing
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.rightMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.largeSpacing

            Kirigami.ListSectionHeader {
                text: "Connection"
                Layout.fillWidth: true
            }

            ComboBox {
                id: uriCombo
                Layout.fillWidth: true
                model: AppController.availableUris
                currentIndex: Math.max(0, AppController.availableUris.indexOf(AppController.currentUri))
                onActivated: (index) => {
                    const uri = AppController.availableUris[index];
                    if (uri && uri !== AppController.currentUri) {
                        AppController.setUri(uri);
                    }
                }
            }

            Label {
                text: AppController.currentUri
                color: Kirigami.Theme.disabledTextColor
                font: Kirigami.Theme.smallFont
                wrapMode: Text.WrapAnywhere
                Layout.fillWidth: true
            }
        }

        actions: [
            Kirigami.Action {
                text: "Virtual Machines"
                icon.name: "computer"
                onTriggered: root.showTopLevelPage(overviewPageComponent)
            },
            Kirigami.Action {
                text: "Storage"
                icon.name: "drive-harddisk"
                onTriggered: root.showTopLevelPage(
                    "qrc:/qt/qml/io/github/krustyvman/Krustyvman/qml/PoolsPage.qml"
                )
            },
            Kirigami.Action {
                text: "Networks"
                icon.name: "network-wired"
                onTriggered: root.showTopLevelPage(
                    "qrc:/qt/qml/io/github/krustyvman/Krustyvman/qml/NetworksPage.qml"
                )
            },
            Kirigami.Action {
                text: "Host"
                icon.name: "computer-laptop"
                onTriggered: root.showTopLevelPage(
                    "qrc:/qt/qml/io/github/krustyvman/Krustyvman/qml/HostPage.qml",
                    function() { HostInfo.reload(AppController.currentUri); }
                )
            },
            Kirigami.Action {
                separator: true
            },
            Kirigami.Action {
                text: "Refresh Now"
                icon.name: "view-refresh"
                shortcut: StandardKey.Refresh
                onTriggered: AppController.refresh()
            }
        ]
    }

    CreateVmDialog { id: createVmDialog }
    RestoreVmDialog { id: restoreVmDialog }
    ConvertVmDialog { id: convertVmDialog }

    Component {
        id: overviewPageComponent

        Kirigami.ScrollablePage {
            id: overviewPage
            title: "Virtual Machines"

            actions: [
                Kirigami.Action {
                    text: "Create VM"
                    icon.name: "list-add"
                    shortcut: StandardKey.New
                    onTriggered: createVmDialog.open()
                },
                Kirigami.Action {
                    text: "Restore Backup…"
                    icon.name: "document-open"
                    enabled: !BackupController.running
                    onTriggered: restoreVmDialog.open()
                },
                Kirigami.Action {
                    text: "Import VM…"
                    icon.name: "document-import"
                    enabled: !ConvertController.running
                    onTriggered: convertVmDialog.open()
                },
                Kirigami.Action {
                    text: "Refresh"
                    icon.name: "view-refresh"
                    displayHint: Kirigami.DisplayHint.IconOnly
                    onTriggered: AppController.refresh()
                }
            ]

            header: ColumnLayout {
                spacing: 0

                Kirigami.InlineMessage {
                    visible: AppController.lastError.length > 0
                    type: Kirigami.MessageType.Error
                    text: AppController.lastError
                    position: Kirigami.InlineMessage.Position.Header
                    Layout.fillWidth: true
                    actions: [
                        Kirigami.Action {
                            text: "Dismiss"
                            icon.name: "dialog-close"
                            onTriggered: AppController.lastError = ""
                        }
                    ]
                }

                ToolBar {
                    Layout.fillWidth: true

                    RowLayout {
                        anchors.fill: parent
                        spacing: Kirigami.Units.smallSpacing

                        Kirigami.SearchField {
                            id: searchField
                            Layout.fillWidth: true
                            placeholderText: "Search by VM name, state, or subtitle"
                            onTextChanged: root.currentSearch = text.trim().toLowerCase()
                        }

                        ComboBox {
                            id: stateFilterCombo
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                            textRole: "text"
                            valueRole: "value"
                            model: [
                                { text: "All states", value: "All states" },
                                { text: "Running", value: "Running" },
                                { text: "Paused", value: "Paused" },
                                { text: "Shutoff", value: "Shutoff" },
                                { text: "Crashed", value: "Crashed" }
                            ]
                            currentIndex: 0
                            onActivated: root.currentStateFilter = currentValue || "All states"
                        }

                        Label {
                            text: root.currentSearch.length > 0 || root.currentStateFilter !== "All states"
                                ? "Showing " + root.filteredVmCount() + " of " + root.totalVmCount
                                : root.totalVmCount + (root.totalVmCount === 1 ? " guest" : " guests")
                            color: Kirigami.Theme.disabledTextColor
                            Layout.leftMargin: Kirigami.Units.smallSpacing
                        }
                    }
                }
            }

            // Status bar: connection, fleet counts and live-polling indicator.
            footer: ToolBar {
                position: ToolBar.Footer

                RowLayout {
                    anchors.fill: parent
                    spacing: Kirigami.Units.largeSpacing

                    Kirigami.Icon {
                        source: "network-server"
                        implicitWidth: Kirigami.Units.iconSizes.small
                        implicitHeight: implicitWidth
                    }
                    Label {
                        text: AppController.currentUri
                        elide: Text.ElideMiddle
                        Layout.maximumWidth: Kirigami.Units.gridUnit * 16
                    }

                    Kirigami.Separator { Layout.fillHeight: true }

                    StatusBadge {
                        text: root.runningVmCount + " running"
                        tone: root.runningVmCount > 0 ? "positive" : "muted"
                        ToolTip.text: root.totalVmCount > 0
                            ? Math.round((root.runningVmCount / root.totalVmCount) * 100) + "% of " + root.totalVmCount + " guests"
                            : "No guests loaded"
                        ToolTip.visible: runningHover.hovered
                        HoverHandler { id: runningHover }
                    }
                    StatusBadge {
                        text: root.pausedVmCount + " paused"
                        tone: root.pausedVmCount > 0 ? "warning" : "muted"
                    }
                    StatusBadge {
                        text: root.offlineVmCount + " shut off"
                    }

                    Kirigami.Separator { Layout.fillHeight: true }

                    Label {
                        text: AppController.poolNames.length + (AppController.poolNames.length === 1 ? " storage pool" : " storage pools")
                        color: Kirigami.Theme.disabledTextColor
                        ToolTip.text: AppController.poolStates.length > 0 ? AppController.poolStates.join(" | ") : "No storage pools"
                        ToolTip.visible: poolHover.hovered
                        HoverHandler { id: poolHover }
                    }
                    Label {
                        text: AppController.netNames.length + (AppController.netNames.length === 1 ? " network" : " networks")
                        color: Kirigami.Theme.disabledTextColor
                        ToolTip.text: AppController.netStates.length > 0 ? AppController.netStates.join(" | ") : "No virtual networks"
                        ToolTip.visible: netHover.hovered
                        HoverHandler { id: netHover }
                    }

                    Item { Layout.fillWidth: true }

                    StatusBadge {
                        text: "Polling live"
                        tone: "active"
                        compact: true
                    }
                }
            }

            ListView {
                id: vmList
                model: root.visibleVmIndices
                reuseItems: false

                delegate: ItemDelegate {
                    id: vmDelegate

                    required property int modelData
                    readonly property string vmName: AppController.vmNames[modelData]
                    readonly property string vmUuid: AppController.vmUuids[modelData]
                    readonly property string vmState: AppController.vmStates[modelData]
                    readonly property string vmSubtitle: AppController.vmSubtitles[modelData]
                    readonly property bool isRunning: vmState === "Running"
                    readonly property bool isPaused: vmState === "Paused"
                    readonly property bool isShutoff: vmState === "Shutoff"
                    readonly property bool isSuspended: vmState === "Suspended"

                    function togglePause() {
                        if (isSuspended) {
                            AppController.wakeVm(vmUuid);
                        } else if (isPaused) {
                            AppController.resumeVm(vmUuid);
                        } else {
                            AppController.pauseVm(vmUuid);
                        }
                    }

                    width: ListView.view.width
                    onClicked: root.openVmDetails(vmUuid)
                    onPressAndHold: vmMenu.popup()

                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: vmMenu.popup()
                    }

                    contentItem: RowLayout {
                        spacing: Kirigami.Units.largeSpacing

                        Kirigami.Icon {
                            source: "computer"
                            implicitWidth: Kirigami.Units.iconSizes.medium
                            implicitHeight: implicitWidth
                            Layout.alignment: Qt.AlignVCenter

                            Kirigami.Icon {
                                visible: vmDelegate.isRunning || vmDelegate.isPaused
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                implicitWidth: Kirigami.Units.iconSizes.small
                                implicitHeight: implicitWidth
                                source: vmDelegate.isPaused ? "media-playback-pause" : "media-playback-start"
                                color: root.toneColor(root.vmTone(vmDelegate.vmState))
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            RowLayout {
                                id: nameRow
                                Layout.fillWidth: true
                                spacing: Kirigami.Units.largeSpacing

                                Label {
                                    text: vmDelegate.vmName
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    Layout.maximumWidth: Math.max(0, nameRow.width - stateBadge.implicitWidth - nameRow.spacing)
                                }

                                StatusBadge {
                                    id: stateBadge
                                    text: vmDelegate.vmState
                                    tone: root.vmTone(vmDelegate.vmState)
                                }

                                Item { Layout.fillWidth: true }
                            }

                            Label {
                                text: vmDelegate.vmSubtitle
                                color: Kirigami.Theme.disabledTextColor
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Label {
                                text: vmDelegate.vmUuid
                                color: Kirigami.Theme.disabledTextColor
                                font.family: "monospace"
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                elide: Text.ElideMiddle
                                Layout.fillWidth: true
                            }
                        }

                        // Inline lifecycle actions (also in the context menu).
                        RowLayout {
                            spacing: 0

                            ToolButton {
                                icon.name: "system-shutdown"
                                text: "Power On"
                                display: AbstractButton.IconOnly
                                visible: vmDelegate.isShutoff
                                onClicked: AppController.startVm(vmDelegate.vmUuid)
                                ToolTip.text: text
                                ToolTip.visible: hovered
                                ToolTip.delay: Kirigami.Units.toolTipDelay
                            }
                            ToolButton {
                                icon.name: (vmDelegate.isPaused || vmDelegate.isSuspended) ? "media-playback-start" : "media-playback-pause"
                                text: (vmDelegate.isPaused || vmDelegate.isSuspended) ? "Resume" : "Pause"
                                display: AbstractButton.IconOnly
                                visible: !vmDelegate.isShutoff
                                enabled: vmDelegate.isRunning || vmDelegate.isPaused || vmDelegate.isSuspended
                                onClicked: vmDelegate.togglePause()
                                ToolTip.text: text
                                ToolTip.visible: hovered
                                ToolTip.delay: Kirigami.Units.toolTipDelay
                            }
                            ToolButton {
                                icon.name: "media-playback-stop"
                                text: "Shut Down"
                                display: AbstractButton.IconOnly
                                visible: !vmDelegate.isShutoff
                                enabled: vmDelegate.isRunning
                                onClicked: AppController.shutdownVm(vmDelegate.vmUuid)
                                ToolTip.text: text
                                ToolTip.visible: hovered
                                ToolTip.delay: Kirigami.Units.toolTipDelay
                            }
                            ToolButton {
                                icon.name: "video-display"
                                text: "Open Console"
                                display: AbstractButton.IconOnly
                                enabled: vmDelegate.isRunning
                                onClicked: AppController.launchConsole(vmDelegate.vmUuid)
                                ToolTip.text: text
                                ToolTip.visible: hovered
                                ToolTip.delay: Kirigami.Units.toolTipDelay
                            }
                            ToolButton {
                                icon.name: "overflow-menu"
                                text: "More Actions"
                                display: AbstractButton.IconOnly
                                down: vmMenu.visible
                                onClicked: vmMenu.popup(this, 0, height)
                                ToolTip.text: text
                                ToolTip.visible: hovered
                                ToolTip.delay: Kirigami.Units.toolTipDelay
                            }
                        }
                    }

                    Menu {
                        id: vmMenu

                        MenuItem {
                            text: "Power On"
                            icon.name: "system-shutdown"
                            enabled: vmDelegate.isShutoff
                            onTriggered: AppController.startVm(vmDelegate.vmUuid)
                        }
                        MenuItem {
                            text: (vmDelegate.isPaused || vmDelegate.isSuspended) ? "Resume" : "Pause"
                            icon.name: (vmDelegate.isPaused || vmDelegate.isSuspended) ? "media-playback-start" : "media-playback-pause"
                            enabled: vmDelegate.isRunning || vmDelegate.isPaused || vmDelegate.isSuspended
                            onTriggered: vmDelegate.togglePause()
                        }
                        MenuItem {
                            text: "Shut Down"
                            icon.name: "media-playback-stop"
                            enabled: vmDelegate.isRunning
                            onTriggered: AppController.shutdownVm(vmDelegate.vmUuid)
                        }
                        MenuItem {
                            text: "Reboot"
                            icon.name: "system-reboot"
                            enabled: vmDelegate.isRunning
                            onTriggered: AppController.rebootVm(vmDelegate.vmUuid)
                        }
                        MenuItem {
                            text: "Force Off"
                            icon.name: "process-stop"
                            enabled: vmDelegate.isRunning || vmDelegate.isPaused || vmDelegate.isSuspended
                            onTriggered: AppController.forceStopVm(vmDelegate.vmUuid)
                        }
                        MenuSeparator {}
                        MenuItem {
                            text: "Open Console"
                            icon.name: "video-display"
                            enabled: vmDelegate.isRunning
                            onTriggered: AppController.launchConsole(vmDelegate.vmUuid)
                        }
                        MenuItem {
                            text: "Details"
                            icon.name: "document-properties"
                            onTriggered: root.openVmDetails(vmDelegate.vmUuid)
                        }
                    }
                }

                Kirigami.PlaceholderMessage {
                    anchors.centerIn: parent
                    width: parent.width - Kirigami.Units.gridUnit * 4
                    visible: AppController.vmNames.length === 0 && AppController.lastError.length === 0
                    icon.name: "computer"
                    text: "No virtual machines available"
                    explanation: "Create a new guest, restore one from backup, or switch to a different libvirt connection."
                    helpfulAction: Kirigami.Action {
                        text: "Create VM"
                        icon.name: "list-add"
                        onTriggered: createVmDialog.open()
                    }
                }

                Kirigami.PlaceholderMessage {
                    anchors.centerIn: parent
                    width: parent.width - Kirigami.Units.gridUnit * 4
                    visible: AppController.vmNames.length > 0 && root.filteredVmCount() === 0
                    icon.name: "edit-find"
                    text: "No guests match the current filter"
                    explanation: "Clear the search term or choose a broader lifecycle state."
                }
            }
        }
    }

    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.ToolBar
    pageStack.globalToolBar.showNavigationButtons: Kirigami.ApplicationHeaderStyle.ShowBackButton
    pageStack.defaultColumnWidth: root.width
    pageStack.initialPage: overviewPageComponent
}
