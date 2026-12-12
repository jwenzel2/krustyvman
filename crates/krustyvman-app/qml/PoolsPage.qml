import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.ScrollablePage {
    id: root
    title: "Storage Pools"

    function poolTone(state) {
        return state === "Running" || state === "Active" ? "positive" : "muted";
    }

    function activePoolCount() {
        let total = 0;
        for (let index = 0; index < AppController.poolStates.length; ++index) {
            const state = AppController.poolStates[index];
            if (state === "Running" || state === "Active") {
                total += 1;
            }
        }
        return total;
    }

    actions: [
        Kirigami.Action {
            text: "Create pool"
            icon.name: "list-add"
            onTriggered: createPoolDialog.open()
        },
        Kirigami.Action {
            text: "Create volume"
            icon.name: "document-new"
            enabled: AppController.poolNames.length > 0
            onTriggered: {
                createVolumeDialog.initialPoolUuid = "";
                createVolumeDialog.open();
            }
        },
        Kirigami.Action {
            text: "Upload volume"
            icon.name: "cloud-upload"
            enabled: AppController.poolNames.length > 0 && !StorageController.running
            onTriggered: {
                uploadVolumeDialog.initialPoolUuid = "";
                uploadVolumeDialog.open();
            }
        },
        Kirigami.Action {
            text: "Refresh"
            icon.name: "view-refresh"
            onTriggered: AppController.refresh()
        }
    ]

    CreatePoolDialog { id: createPoolDialog }
    UploadVolumeDialog { id: uploadVolumeDialog }
    CreateVolumeDialog { id: createVolumeDialog }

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
            title: "Storage capacity control"
            subtitle: "Manage active pools, create volumes, and keep backing storage healthy."
            iconName: "drive-harddisk"

            content: [
                Flow {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.largeSpacing

                    MetricTile {
                        title: "Defined pools"
                        value: AppController.poolNames.length.toString()
                        detail: "All storage pools on this connection"
                        iconName: "drive-harddisk"
                        emphasized: true
                    }

                    MetricTile {
                        title: "Active pools"
                        value: root.activePoolCount().toString()
                        detail: "Pools currently serving storage"
                        iconName: "media-playback-start"
                    }
                }
            ]
        }

        Repeater {
            model: AppController.poolNames.length

            delegate: Kirigami.AbstractCard {
                readonly property string poolName: AppController.poolNames[index]
                readonly property string poolUuid: AppController.poolUuids[index]
                readonly property string poolState: AppController.poolStates[index]
                readonly property string poolSubtitle: AppController.poolSubtitles[index]
                readonly property bool isActive: poolState === "Running" || poolState === "Active"
                readonly property bool isInactive: poolState === "Inactive"

                Layout.fillWidth: true
                showClickFeedback: true

                onClicked: {
                    PoolDetails.loadFromUuid(AppController.currentUri, poolUuid);
                    applicationWindow().pageStack.push("qrc:/qt/qml/io/github/krustyvman/Krustyvman/qml/PoolDetailsPage.qml");
                }

                contentItem: ColumnLayout {
                    spacing: Kirigami.Units.largeSpacing

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.largeSpacing

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing

                            RowLayout {
                                Layout.fillWidth: true

                                Kirigami.Heading {
                                    level: 2
                                    text: poolName
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                }

                                StatusBadge {
                                    text: poolState
                                    tone: root.poolTone(poolState)
                                }
                            }

                            Label {
                                text: poolSubtitle
                                Layout.fillWidth: true
                                wrapMode: Text.WordWrap
                                color: Kirigami.Theme.disabledTextColor
                            }

                            Label {
                                text: poolUuid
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
                            onClicked: AppController.startPool(poolUuid)
                        }

                        Button {
                            text: "Stop"
                            icon.name: "media-playback-stop"
                            enabled: isActive
                            onClicked: AppController.stopPool(poolUuid)
                        }

                        Button {
                            text: "Refresh"
                            icon.name: "view-refresh"
                            enabled: isActive
                            onClicked: AppController.refreshPool(poolUuid)
                        }

                        Button {
                            text: "Create volume"
                            icon.name: "document-new"
                            enabled: isActive
                            onClicked: {
                                createVolumeDialog.initialPoolUuid = poolUuid;
                                createVolumeDialog.open();
                            }
                        }

                        Button {
                            text: "Upload"
                            icon.name: "cloud-upload"
                            enabled: isActive && !StorageController.running
                            onClicked: {
                                uploadVolumeDialog.initialPoolUuid = poolUuid;
                                uploadVolumeDialog.open();
                            }
                        }

                        Button {
                            text: "Delete"
                            icon.name: "edit-delete"
                            onClicked: {
                                deleteDialog.poolUuid = poolUuid;
                                deleteDialog.poolName = poolName;
                                deleteDialog.open();
                            }
                        }
                    }
                }
            }
        }

        Kirigami.PlaceholderMessage {
            visible: AppController.poolNames.length === 0 && AppController.lastError.length === 0
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.gridUnit * 4
            icon.name: "drive-harddisk"
            text: "No storage pools"
            explanation: "Create a pool to manage VM disk images, ISOs, or uploaded volumes."
        }
    }

    Kirigami.PromptDialog {
        id: deleteDialog
        property string poolUuid: ""
        property string poolName: ""
        title: "Delete pool"
        subtitle: "Delete storage pool \"" + poolName + "\"? This removes the pool definition from libvirt but does not erase volumes on disk."
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: AppController.deletePool(poolUuid)
    }
}
