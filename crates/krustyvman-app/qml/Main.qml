// Phase 2 slice 2: Kirigami window with VM action buttons + auto-polling.
//
// AppController is a QML singleton (registered from Rust). On load we
// kick off the 2s polling tick, then build a card per VM with action
// buttons whose enabled state mirrors the VM's current libvirt state.
// A global drawer hosts the connection switcher (qemu:///system vs
// qemu:///session) backed by AppController.availableUris.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.ApplicationWindow {
    id: root
    title: "Krustyvman"
    width: 1000
    height: 650

    Component.onCompleted: {
        AppController.refresh();
        AppController.startPolling();
    }

    globalDrawer: Kirigami.GlobalDrawer {
        title: "Krustyvman"
        titleIcon: "computer"
        isMenu: false
        modal: false
        collapsible: true

        topContent: ColumnLayout {
            spacing: Kirigami.Units.smallSpacing

            Kirigami.Heading {
                level: 4
                text: i18n("Connection")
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
                opacity: 0.6
                font.pixelSize: Kirigami.Units.gridUnit * 0.8
                Layout.fillWidth: true
                wrapMode: Text.WrapAnywhere
            }
        }

        actions: [
            Kirigami.Action {
                text: i18n("Refresh now")
                icon.name: "view-refresh"
                onTriggered: AppController.refresh()
            }
        ]
    }

    pageStack.initialPage: Kirigami.ScrollablePage {
        title: i18n("Virtual Machines")

        actions: [
            Kirigami.Action {
                text: i18n("Refresh")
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
                    text: i18n("Dismiss")
                    icon.name: "dialog-close"
                    onTriggered: AppController.lastError = ""
                }
            ]
        }

        ColumnLayout {
            spacing: 0

            Repeater {
                model: AppController.vmNames.length

                Kirigami.AbstractCard {
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.smallSpacing

                    readonly property string vmName: AppController.vmNames[index]
                    readonly property string vmUuid: AppController.vmUuids[index]
                    readonly property string vmState: AppController.vmStates[index]
                    readonly property string vmSubtitle: AppController.vmSubtitles[index]
                    readonly property bool isRunning: vmState === "Running"
                    readonly property bool isPaused: vmState === "Paused"
                    readonly property bool isShutoff: vmState === "Shutoff"

                    // Click anywhere on the card (except the action buttons)
                    // to drill into the VM details page.
                    showClickFeedback: true
                    onClicked: {
                        VmDetails.loadFromUuid(AppController.currentUri, vmUuid);
                        root.pageStack.push("qrc:/qt/qml/io/github/krustyvman/Krustyvman/qml/VmDetailsPage.qml");
                    }

                    contentItem: ColumnLayout {
                        spacing: Kirigami.Units.smallSpacing

                        RowLayout {
                            spacing: Kirigami.Units.largeSpacing
                            Layout.fillWidth: true

                            Rectangle {
                                implicitWidth: Kirigami.Units.iconSizes.small
                                implicitHeight: Kirigami.Units.iconSizes.small
                                radius: width / 2
                                color: {
                                    if (isRunning) return Kirigami.Theme.positiveTextColor;
                                    if (isPaused) return Kirigami.Theme.neutralTextColor;
                                    if (vmState === "Crashed") return Kirigami.Theme.negativeTextColor;
                                    return Kirigami.Theme.disabledTextColor;
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Kirigami.Heading {
                                    level: 3
                                    text: vmName
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                }

                                Label {
                                    text: vmSubtitle
                                    opacity: 0.7
                                    font.pixelSize: Kirigami.Units.gridUnit * 0.8
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                }
                            }

                            Label {
                                text: vmUuid
                                opacity: 0.5
                                font.family: "monospace"
                                font.pixelSize: Kirigami.Units.gridUnit * 0.7
                            }
                        }

                        // Action toolbar — buttons enabled by VM state.
                        RowLayout {
                            spacing: Kirigami.Units.smallSpacing
                            Layout.fillWidth: true

                            Button {
                                text: i18n("Start")
                                icon.name: "media-playback-start"
                                enabled: isShutoff
                                onClicked: AppController.startVm(vmUuid)
                            }
                            Button {
                                text: i18n("Shutdown")
                                icon.name: "system-shutdown"
                                enabled: isRunning
                                onClicked: AppController.shutdownVm(vmUuid)
                            }
                            Button {
                                text: i18n("Reboot")
                                icon.name: "system-reboot"
                                enabled: isRunning
                                onClicked: AppController.rebootVm(vmUuid)
                            }
                            Button {
                                text: isPaused ? i18n("Resume") : i18n("Pause")
                                icon.name: isPaused ? "media-playback-start" : "media-playback-pause"
                                enabled: isRunning || isPaused
                                onClicked: {
                                    if (isPaused) AppController.resumeVm(vmUuid);
                                    else AppController.pauseVm(vmUuid);
                                }
                            }
                            Button {
                                text: i18n("Force off")
                                icon.name: "process-stop"
                                enabled: isRunning || isPaused
                                onClicked: AppController.forceStopVm(vmUuid)
                            }
                            Button {
                                text: i18n("Console")
                                icon.name: "video-display"
                                enabled: isRunning
                                onClicked: AppController.launchConsole(vmUuid)
                            }
                            Item { Layout.fillWidth: true }
                        }
                    }
                }
            }

            // Empty-state placeholder.
            Kirigami.PlaceholderMessage {
                visible: AppController.vmNames.length === 0 && AppController.lastError.length === 0
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.gridUnit * 4
                icon.name: "computer"
                text: i18n("No virtual machines")
                explanation: i18n("Connection: %1", AppController.currentUri)
            }
        }
    }
}
