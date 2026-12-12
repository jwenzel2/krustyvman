import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.ScrollablePage {
    id: root
    title: "Virtual Networks"

    function networkTone(state) {
        return state === "Active" || state === "Running" ? "positive" : "muted";
    }

    function activeNetworkCount() {
        let total = 0;
        for (let index = 0; index < AppController.netStates.length; ++index) {
            const state = AppController.netStates[index];
            if (state === "Active" || state === "Running") {
                total += 1;
            }
        }
        return total;
    }

    actions: [
        Kirigami.Action {
            text: "Create network"
            icon.name: "list-add"
            onTriggered: createNetworkDialog.open()
        },
        Kirigami.Action {
            text: "Refresh"
            icon.name: "view-refresh"
            onTriggered: AppController.refresh()
        }
    ]

    CreateNetworkDialog { id: createNetworkDialog }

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

        SectionPanel {
            Layout.fillWidth: true
            title: "Virtual switching"
            subtitle: "Track guest network availability and control libvirt network lifecycles."
            iconName: "network-wired"

            content: [
                Flow {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.largeSpacing

                    MetricTile {
                        title: "Defined networks"
                        value: AppController.netNames.length.toString()
                        detail: "All virtual networks on this connection"
                        iconName: "network-wired"
                        emphasized: true
                    }

                    MetricTile {
                        title: "Active networks"
                        value: root.activeNetworkCount().toString()
                        detail: "Networks currently available to guests"
                        iconName: "media-playback-start"
                    }
                }
            ]
        }

        Repeater {
            model: AppController.netNames.length

            delegate: Kirigami.AbstractCard {
                readonly property string netName: AppController.netNames[index]
                readonly property string netUuid: AppController.netUuids[index]
                readonly property string netState: AppController.netStates[index]
                readonly property string netSubtitle: AppController.netSubtitles[index]
                readonly property bool isActive: netState === "Active" || netState === "Running"
                readonly property bool isInactive: netState === "Inactive"

                Layout.fillWidth: true
                showClickFeedback: true

                onClicked: {
                    NetworkDetails.loadFromUuid(AppController.currentUri, netUuid);
                    applicationWindow().pageStack.push("qrc:/qt/qml/io/github/krustyvman/Krustyvman/qml/NetworkDetailsPage.qml");
                }

                contentItem: ColumnLayout {
                    spacing: Kirigami.Units.largeSpacing

                    RowLayout {
                        Layout.fillWidth: true

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing

                            RowLayout {
                                Layout.fillWidth: true

                                Kirigami.Heading {
                                    level: 2
                                    text: netName
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                }

                                StatusBadge {
                                    text: netState
                                    tone: root.networkTone(netState)
                                }
                            }

                            Label {
                                text: netSubtitle
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                color: Kirigami.Theme.disabledTextColor
                            }

                            Label {
                                text: netUuid
                                font.family: "monospace"
                                color: Kirigami.Theme.disabledTextColor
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
                            enabled: isInactive
                            onClicked: AppController.startNetwork(netUuid)
                        }

                        Button {
                            text: "Stop"
                            icon.name: "media-playback-stop"
                            enabled: isActive
                            onClicked: AppController.stopNetwork(netUuid)
                        }

                        Button {
                            text: "Delete"
                            icon.name: "edit-delete"
                            onClicked: {
                                deleteDialog.netUuid = netUuid;
                                deleteDialog.netName = netName;
                                deleteDialog.open();
                            }
                        }
                    }
                }
            }
        }

        Kirigami.PlaceholderMessage {
            visible: AppController.netNames.length === 0 && AppController.lastError.length === 0
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.gridUnit * 4
            icon.name: "network-wired"
            text: "No virtual networks"
            explanation: "Create a network to provide NAT, bridge, routed, or isolated connectivity for guests."
        }
    }

    Kirigami.PromptDialog {
        id: deleteDialog
        property string netUuid: ""
        property string netName: ""
        title: "Delete network"
        subtitle: "Delete virtual network \"" + netName + "\"? VMs attached to it will lose connectivity."
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: AppController.deleteNetwork(netUuid)
    }
}
