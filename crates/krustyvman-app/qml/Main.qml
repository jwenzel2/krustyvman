import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.ApplicationWindow {
    id: root
    title: "Krustyvman"
    width: 1280
    height: 820

    readonly property int totalVmCount: AppController.vmNames.length
    readonly property int runningVmCount: countVmStates(["Running"])
    readonly property int pausedVmCount: countVmStates(["Paused"])
    readonly property int offlineVmCount: Math.max(0, totalVmCount - runningVmCount - pausedVmCount)
    property string currentStateFilter: "All states"
    property string currentSearch: ""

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
        let total = 0;
        for (let index = 0; index < AppController.vmNames.length; ++index) {
            if (vmMatchesFilter(
                AppController.vmNames[index],
                AppController.vmSubtitles[index],
                AppController.vmStates[index]
            )) {
                total += 1;
            }
        }
        return total;
    }

    function showTopLevelPage(pageTarget, beforeShow) {
        if (beforeShow) {
            beforeShow();
        }
        root.pageStack.clear();
        root.pageStack.push(pageTarget);
    }

    Component.onCompleted: {
        AppController.refresh();
        AppController.startPolling();
    }

    globalDrawer: Kirigami.GlobalDrawer {
        title: "Krustyvman"
        titleIcon: "qrc:/qt/qml/io/github/krustyvman/Krustyvman/icon.png"
        isMenu: false
        modal: false
        collapsible: true

        topContent: ColumnLayout {
            spacing: Kirigami.Units.smallSpacing

            Kirigami.Heading {
                level: 4
                text: "Libvirt connection"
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
                opacity: 0.62
                wrapMode: Text.WrapAnywhere
                Layout.fillWidth: true
                font.pixelSize: Kirigami.Units.gridUnit * 0.82
            }
        }

        actions: [
            Kirigami.Action {
                text: "Overview"
                icon.name: "view-dashboard"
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
                icon.name: "computer"
                onTriggered: root.showTopLevelPage(
                    "qrc:/qt/qml/io/github/krustyvman/Krustyvman/qml/HostPage.qml",
                    function() { HostInfo.reload(AppController.currentUri); }
                )
            },
            Kirigami.Action {
                text: "Refresh now"
                icon.name: "view-refresh"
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
            title: "KVM Fleet"

            actions: [
                Kirigami.Action {
                    text: "Create VM"
                    icon.name: "list-add"
                    onTriggered: createVmDialog.open()
                },
                Kirigami.Action {
                    text: "Restore backup"
                    icon.name: "document-open"
                    enabled: !BackupController.running
                    onTriggered: restoreVmDialog.open()
                },
                Kirigami.Action {
                    text: "Import VM"
                    icon.name: "document-import"
                    enabled: !ConvertController.running
                    onTriggered: convertVmDialog.open()
                },
                Kirigami.Action {
                    text: "Refresh"
                    icon.name: "view-refresh"
                    onTriggered: AppController.refresh()
                }
            ]

            header: Kirigami.InlineMessage {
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

            ColumnLayout {
                width: parent.width
                spacing: Kirigami.Units.largeSpacing

                Rectangle {
                    Layout.fillWidth: true
                    radius: Kirigami.Units.largeSpacing
                    color: Qt.rgba(
                        Kirigami.Theme.highlightColor.r,
                        Kirigami.Theme.highlightColor.g,
                        Kirigami.Theme.highlightColor.b,
                        0.10
                    )
                    border.width: 1
                    border.color: Qt.rgba(
                        Kirigami.Theme.highlightColor.r,
                        Kirigami.Theme.highlightColor.g,
                        Kirigami.Theme.highlightColor.b,
                        0.24
                    )

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.largeSpacing
                        spacing: Kirigami.Units.largeSpacing

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.largeSpacing

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: Kirigami.Units.smallSpacing

                                Kirigami.Heading {
                                    level: 1
                                    text: "Virtual machine control plane"
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                }

                                Label {
                                    text: "Operate libvirt guests, storage pools, and networks from a dashboard built around state, capacity, and the next action."
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    opacity: 0.82
                                }
                            }

                            ColumnLayout {
                                spacing: Kirigami.Units.smallSpacing
                                Layout.alignment: Qt.AlignTop

                                StatusBadge {
                                    text: "Polling live"
                                    tone: "active"
                                }

                                Label {
                                    text: AppController.currentUri
                                    font.family: "monospace"
                                    opacity: 0.7
                                }
                            }
                        }

                        Flow {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.largeSpacing

                            MetricTile {
                                title: "Running"
                                value: root.runningVmCount.toString()
                                detail: root.totalVmCount > 0
                                    ? Math.round((root.runningVmCount / root.totalVmCount) * 100) + "% of fleet"
                                    : "No guests loaded"
                                iconName: "media-playback-start"
                                emphasized: true
                            }

                            MetricTile {
                                title: "Paused"
                                value: root.pausedVmCount.toString()
                                detail: "Guests waiting for resume"
                                iconName: "media-playback-pause"
                            }

                            MetricTile {
                                title: "Shut off"
                                value: root.offlineVmCount.toString()
                                detail: "Ready for maintenance, rename, or clone"
                                iconName: "media-playback-stop"
                            }

                            MetricTile {
                                title: "Storage pools"
                                value: AppController.poolNames.length.toString()
                                detail: AppController.poolStates.length > 0
                                    ? AppController.poolStates.join(" | ")
                                    : "No storage pools"
                                iconName: "drive-harddisk"
                            }

                            MetricTile {
                                title: "Networks"
                                value: AppController.netNames.length.toString()
                                detail: AppController.netStates.length > 0
                                    ? AppController.netStates.join(" | ")
                                    : "No virtual networks"
                                iconName: "network-wired"
                            }
                        }
                    }
                }

                SectionPanel {
                    Layout.fillWidth: true
                    title: "Guest inventory"
                    subtitle: "Find VMs quickly and narrow the list by lifecycle state."
                    iconName: "view-list-details"

                    content: [
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.largeSpacing

                            TextField {
                                id: searchField
                                Layout.fillWidth: true
                                placeholderText: "Search by VM name, state, or subtitle"
                                onTextChanged: root.currentSearch = text.trim().toLowerCase()
                            }

                            ComboBox {
                                id: stateFilterCombo
                                Layout.preferredWidth: Kirigami.Units.gridUnit * 11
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
                        },

                        Label {
                            Layout.fillWidth: true
                            text: root.currentSearch.length > 0 || root.currentStateFilter !== "All states"
                                ? "Showing " + root.filteredVmCount() + " of " + root.totalVmCount + " guests"
                                : "Showing all " + root.totalVmCount + " guests"
                            opacity: 0.62
                        }
                    ]
                }

                Repeater {
                    model: AppController.vmNames.length

                    delegate: Kirigami.AbstractCard {
                        readonly property string vmName: AppController.vmNames[index]
                        readonly property string vmUuid: AppController.vmUuids[index]
                        readonly property string vmState: AppController.vmStates[index]
                        readonly property string vmSubtitle: AppController.vmSubtitles[index]
                        readonly property bool isRunning: vmState === "Running"
                        readonly property bool isPaused: vmState === "Paused"
                        readonly property bool isShutoff: vmState === "Shutoff"
                        readonly property bool isSuspended: vmState === "Suspended"
                        readonly property bool matchesFilter: root.vmMatchesFilter(vmName, vmSubtitle, vmState)

                        visible: matchesFilter
                        Layout.fillWidth: true
                        Layout.maximumHeight: visible ? implicitHeight : 0
                        Layout.margins: visible ? 0 : -Kirigami.Units.smallSpacing
                        showClickFeedback: true

                        onClicked: {
                            VmDetails.loadFromUuid(AppController.currentUri, vmUuid);
                            root.pageStack.push("qrc:/qt/qml/io/github/krustyvman/Krustyvman/qml/VmDetailsPage.qml");
                        }

                        contentItem: ColumnLayout {
                            spacing: Kirigami.Units.largeSpacing

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Kirigami.Units.largeSpacing

                                Rectangle {
                                    implicitWidth: Kirigami.Units.gridUnit * 4
                                    implicitHeight: implicitWidth
                                    radius: Kirigami.Units.largeSpacing
                                    color: Qt.rgba(
                                        Kirigami.Theme.backgroundColor.r,
                                        Kirigami.Theme.backgroundColor.g,
                                        Kirigami.Theme.backgroundColor.b,
                                        0.88
                                    )
                                    border.width: 1
                                    border.color: Qt.rgba(
                                        root.toneColor(root.vmTone(vmState)).r,
                                        root.toneColor(root.vmTone(vmState)).g,
                                        root.toneColor(root.vmTone(vmState)).b,
                                        0.28
                                    )

                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        source: isRunning ? "media-playback-start" : (isPaused ? "media-playback-pause" : "computer")
                                        implicitWidth: Kirigami.Units.iconSizes.medium
                                        implicitHeight: implicitWidth
                                        color: {
                                            switch (root.vmTone(vmState)) {
                                            case "positive":
                                                return Kirigami.Theme.positiveTextColor;
                                            case "warning":
                                                return Kirigami.Theme.neutralTextColor;
                                            case "negative":
                                                return Kirigami.Theme.negativeTextColor;
                                            default:
                                                return Kirigami.Theme.textColor;
                                            }
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: Kirigami.Units.smallSpacing

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: Kirigami.Units.smallSpacing

                                        Kirigami.Heading {
                                            level: 2
                                            text: vmName
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                        }

                                        StatusBadge {
                                            text: vmState
                                            tone: root.vmTone(vmState)
                                        }
                                    }

                                    Label {
                                        text: vmSubtitle
                                        opacity: 0.74
                                        Layout.fillWidth: true
                                        wrapMode: Text.WordWrap
                                    }

                                    Label {
                                        text: vmUuid
                                        opacity: 0.52
                                        font.family: "monospace"
                                        font.pixelSize: Kirigami.Units.gridUnit * 0.76
                                        Layout.fillWidth: true
                                        elide: Text.ElideMiddle
                                    }
                                }
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: Kirigami.Units.smallSpacing

                                Button {
                                    text: "Start"
                                    icon.name: "media-playback-start"
                                    enabled: isShutoff
                                    onClicked: AppController.startVm(vmUuid)
                                }

                                Button {
                                    text: (isPaused || isSuspended) ? "Resume" : "Pause"
                                    icon.name: (isPaused || isSuspended) ? "media-playback-start" : "media-playback-pause"
                                    enabled: isRunning || isPaused || isSuspended
                                    onClicked: {
                                        if (isSuspended) {
                                            AppController.wakeVm(vmUuid);
                                        } else if (isPaused) {
                                            AppController.resumeVm(vmUuid);
                                        } else {
                                            AppController.pauseVm(vmUuid);
                                        }
                                    }
                                }

                                Button {
                                    text: "Shutdown"
                                    icon.name: "system-shutdown"
                                    enabled: isRunning
                                    onClicked: AppController.shutdownVm(vmUuid)
                                }

                                Button {
                                    text: "Reboot"
                                    icon.name: "system-reboot"
                                    enabled: isRunning
                                    onClicked: AppController.rebootVm(vmUuid)
                                }

                                Button {
                                    text: "Force off"
                                    icon.name: "process-stop"
                                    enabled: isRunning || isPaused || isSuspended
                                    onClicked: AppController.forceStopVm(vmUuid)
                                }

                                Button {
                                    text: "Console"
                                    icon.name: "video-display"
                                    enabled: isRunning
                                    onClicked: AppController.launchConsole(vmUuid)
                                }

                                Button {
                                    text: "Details"
                                    icon.name: "go-next-symbolic"
                                    onClicked: {
                                        VmDetails.loadFromUuid(AppController.currentUri, vmUuid);
                                        root.pageStack.push("qrc:/qt/qml/io/github/krustyvman/Krustyvman/qml/VmDetailsPage.qml");
                                    }
                                }
                            }
                        }
                    }
                }

                Kirigami.PlaceholderMessage {
                    visible: AppController.vmNames.length === 0 && AppController.lastError.length === 0
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.gridUnit * 3
                    icon.name: "computer"
                    text: "No virtual machines available"
                    explanation: "Create a new guest, restore one from backup, or switch to a different libvirt connection."
                }

                Kirigami.PlaceholderMessage {
                    visible: AppController.vmNames.length > 0
                        && root.filteredVmCount() === 0
                    Layout.fillWidth: true
                    icon.name: "edit-find"
                    text: "No guests match the current filter"
                    explanation: "Clear the search term or choose a broader lifecycle state."
                }
            }
        }
    }

    pageStack.globalToolBar.style: Kirigami.ApplicationHeaderStyle.Auto
    pageStack.defaultColumnWidth: root.width
    pageStack.initialPage: overviewPageComponent
}
