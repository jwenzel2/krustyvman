// Phase 3: Per-pool details page.
//
// Pushed from PoolsPage when the user taps a pool card. Shows pool
// properties (type, state, target path, capacity breakdown, autostart)
// plus the volume list via the Volumes singleton. Actions mirror the
// per-pool buttons on PoolsPage (start/stop/refresh/delete) plus
// new-volume and upload-volume.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.ScrollablePage {
    id: root
    title: PoolDetails.name.length > 0 ? PoolDetails.name : "Storage Pool"

    readonly property bool isActive: PoolDetails.state === "Running" || PoolDetails.state === "Active"
    readonly property bool isInactive: PoolDetails.state === "Inactive"

    function reloadVolumes() {
        PoolDetails.loadFromUuid(AppController.currentUri, PoolDetails.uuid);
        Volumes.loadFor(AppController.currentUri, PoolDetails.uuid);
    }

    actions: [
        Kirigami.Action {
            text: "Start"
            icon.name: "media-playback-start"
            enabled: isInactive
            onTriggered: {
                AppController.startPool(PoolDetails.uuid);
                reloadAfterDelay.start();
            }
        },
        Kirigami.Action {
            text: "Stop"
            icon.name: "media-playback-stop"
            enabled: isActive
            onTriggered: {
                AppController.stopPool(PoolDetails.uuid);
                reloadAfterDelay.start();
            }
        },
        Kirigami.Action {
            text: "Refresh"
            icon.name: "view-refresh"
            enabled: isActive
            onTriggered: {
                AppController.refreshPool(PoolDetails.uuid);
                reloadAfterDelay.start();
            }
        },
        Kirigami.Action {
            text: "New volume"
            icon.name: "document-new"
            enabled: isActive
            onTriggered: {
                createVolumeDialog.initialPoolUuid = PoolDetails.uuid;
                createVolumeDialog.open();
            }
        },
        Kirigami.Action {
            text: "Upload volume"
            icon.name: "cloud-upload"
            enabled: isActive && !StorageController.running
            onTriggered: {
                uploadVolumeDialog.initialPoolUuid = PoolDetails.uuid;
                uploadVolumeDialog.open();
            }
        },
        Kirigami.Action {
            text: "Delete pool"
            icon.name: "edit-delete"
            onTriggered: deleteDialog.open()
        }
    ]

    // Reload pool details (and volumes) after a state-changing action.
    Timer {
        id: reloadAfterDelay
        interval: 500
        repeat: false
        onTriggered: {
            root.reloadVolumes();
        }
    }

    CreateVolumeDialog { id: createVolumeDialog }
    UploadVolumeDialog { id: uploadVolumeDialog }

    Connections {
        target: StorageController
        function onRunningChanged() {
            if (!StorageController.running && StorageController.lastError.length === 0
                && StorageController.lastResult.length > 0) {
                root.reloadVolumes();
            }
        }
    }

    FileDialog {
        id: downloadDialog
        title: "Download volume"
        fileMode: FileDialog.SaveFile
        currentFolder: StandardPaths.writableLocation(StandardPaths.HomeLocation)
        nameFilters: ["All files (*)"]
        onAccepted: {
            const path = selectedFile.toString().replace(/^file:\/\//, "");
            StorageController.downloadVolume(
                AppController.currentUri,
                PoolDetails.uuid,
                downloadDialog.selectedName,
                path
            );
        }
        property string selectedName: ""
    }

    header: Kirigami.InlineMessage {
        visible: PoolDetails.lastError.length > 0 || StorageController.lastError.length > 0
        type: Kirigami.MessageType.Error
        text: PoolDetails.lastError.length > 0 ? PoolDetails.lastError : StorageController.lastError
        position: Kirigami.InlineMessage.Position.Header
        Layout.fillWidth: true
        actions: [
            Kirigami.Action {
                text: "Dismiss"
                icon.name: "dialog-close"
                onTriggered: {
                    PoolDetails.lastError = "";
                    StorageController.lastError = "";
                }
            }
        ]
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true

        // Pool info card.
        Kirigami.FormLayout {
            Layout.fillWidth: true

            Label {
                Kirigami.FormData.label: "Name:"
                text: PoolDetails.name
            }
            Label {
                Kirigami.FormData.label: "UUID:"
                text: PoolDetails.uuid
                font.family: "monospace"
            }
            Label {
                Kirigami.FormData.label: "Type:"
                text: PoolDetails.poolType
            }
            Label {
                Kirigami.FormData.label: "State:"
                text: PoolDetails.state
            }
            Label {
                Kirigami.FormData.label: "Target path:"
                text: PoolDetails.targetPath.length > 0 ? PoolDetails.targetPath : "(none)"
                font.family: "monospace"
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: "Capacity"
            }

            Label {
                Kirigami.FormData.label: "Total:"
                text: PoolDetails.capacity
            }
            Label {
                Kirigami.FormData.label: "Used:"
                text: PoolDetails.allocation
            }
            Label {
                Kirigami.FormData.label: "Available:"
                text: PoolDetails.available
            }

            Kirigami.Separator {
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label: "Flags"
            }

            CheckBox {
                Kirigami.FormData.label: "Autostart:"
                checked: PoolDetails.autostart
                onToggled: PoolDetails.toggleAutostart(AppController.currentUri)
            }
            Label {
                Kirigami.FormData.label: "Persistent:"
                text: PoolDetails.persistent ? "Yes" : "No"
            }
        }

        Kirigami.Separator { Layout.fillWidth: true }

        // Volumes section.
        Kirigami.Heading {
            level: 3
            text: "Volumes (" + Volumes.names.length + ")"
        }

        Label {
            text: StorageController.statusMessage
            visible: StorageController.statusMessage.length > 0
            color: Kirigami.Theme.disabledTextColor
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        Label {
            text: StorageController.lastResult.length > 0 && StorageController.lastError.length === 0
                ? StorageController.lastResult
                : ""
            visible: text.length > 0
            color: Kirigami.Theme.positiveTextColor
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        Kirigami.PlaceholderMessage {
            visible: Volumes.names.length === 0 && isActive
            Layout.fillWidth: true
            icon.name: "drive-harddisk"
            text: "No storage images"
            explanation: "Create or upload a volume to this pool. ISO, qcow2, raw, and other libvirt-managed images will appear here."
        }

        Label {
            visible: !isActive
            text: "Pool is inactive — start it to view volumes."
            color: Kirigami.Theme.disabledTextColor
        }

        Repeater {
            model: Volumes.names.length

            Kirigami.AbstractCard {
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.smallSpacing

                contentItem: ColumnLayout {
                    spacing: Kirigami.Units.smallSpacing

                    RowLayout {
                        Layout.fillWidth: true
                        Kirigami.Heading {
                            level: 4
                            text: Volumes.names[index]
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Label {
                            text: Volumes.kinds[index]
                            color: Kirigami.Theme.disabledTextColor
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                        }
                    }
                    Label {
                        text: Volumes.subtitles[index]
                        color: Kirigami.Theme.disabledTextColor
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Label {
                        text: Volumes.paths[index]
                        color: Kirigami.Theme.disabledTextColor
                        font.family: "monospace"
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        Layout.fillWidth: true
                        elide: Text.ElideMiddle
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        Button {
                            text: "Download"
                            icon.name: "document-save"
                            enabled: !StorageController.running
                            onClicked: {
                                downloadDialog.selectedName = Volumes.names[index];
                                downloadDialog.currentFile = "file://" + StandardPaths.writableLocation(StandardPaths.HomeLocation) + "/" + Volumes.names[index];
                                downloadDialog.open();
                            }
                        }

                        Button {
                            text: "Rename"
                            icon.name: "edit-rename"
                            enabled: !StorageController.running
                            onClicked: {
                                renameDialog.oldName = Volumes.names[index];
                                renameDialog.newName = Volumes.names[index];
                                renameDialog.open();
                            }
                        }

                        Button {
                            text: "Delete"
                            icon.name: "edit-delete"
                            enabled: !StorageController.running
                            onClicked: {
                                deleteVolumeDialog.volName = Volumes.names[index];
                                deleteVolumeDialog.open();
                            }
                        }
                    }
                }
            }
        }
    }

    Kirigami.Dialog {
        id: renameDialog
        title: "Rename volume"
        property string oldName: ""
        property string newName: ""
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        preferredWidth: Kirigami.Units.gridUnit * 28
        padding: Kirigami.Units.largeSpacing

        onAccepted: {
            if (newNameField.text.trim().length === 0) {
                return;
            }
            StorageController.renameVolume(
                AppController.currentUri,
                PoolDetails.uuid,
                oldName,
                newNameField.text.trim()
            );
        }

        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing
            Label {
                text: "Rename the libvirt volume. This is implemented as copy to the new name, then remove the old one."
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            TextField {
                id: newNameField
                text: renameDialog.newName
                placeholderText: "disk.qcow2"
                Layout.fillWidth: true
            }
        }
    }

    Kirigami.PromptDialog {
        id: deleteVolumeDialog
        property string volName: ""
        title: "Delete volume"
        subtitle: "Delete storage image \"" + volName + "\" from this pool?"
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: {
            StorageController.deleteVolume(
                AppController.currentUri,
                PoolDetails.uuid,
                volName
            );
            root.reloadVolumes();
        }
    }

    Kirigami.PromptDialog {
        id: deleteDialog
        title: "Delete pool"
        subtitle: "Delete storage pool \"" + PoolDetails.name + "\"? This removes the pool definition from libvirt but does not erase volumes on disk."
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: {
            AppController.deletePool(PoolDetails.uuid);
            applicationWindow().pageStack.pop();
        }
    }

    Component.onCompleted: {
        if (PoolDetails.loaded && isActive) {
            Volumes.loadFor(AppController.currentUri, PoolDetails.uuid);
        }
    }
}
