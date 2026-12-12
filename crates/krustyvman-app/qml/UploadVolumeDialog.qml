// Phase 3: Upload a local image file into a storage pool as a volume.
//
// Backed by StorageController.uploadVolume which streams the file via
// the libvirt stream API on a worker thread. The .qcow2 suffix on the
// volume name makes libvirt format the new volume as qcow2; anything
// else becomes raw (matches the backend heuristic in storage.rs).

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Dialog {
    id: root

    // Set by the caller before open(). Pre-selects the pool in the combo.
    property string initialPoolUuid: ""

    title: "Upload volume"
    standardButtons: StorageController.running ? Kirigami.Dialog.Cancel : (Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel)
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 34
    closePolicy: StorageController.running ? Popup.NoAutoClose : (Popup.CloseOnEscape | Popup.CloseOnPressOutside)

    onVisibleChanged: {
        if (visible) {
            AppController.refresh();
            sourceField.text = "";
            nameField.text = "";
            if (initialPoolUuid.length > 0) {
                const idx = AppController.poolUuids.indexOf(initialPoolUuid);
                if (idx >= 0) {
                    poolCombo.currentIndex = idx;
                }
            }
        }
    }

    // Refresh the pool listing after a successful upload so the new volume
    // shows up when we wire in the pool details page.
    Connections {
        target: StorageController
        function onRunningChanged() {
            if (!StorageController.running && StorageController.lastResult.length > 0
                && StorageController.lastError.length === 0) {
                AppController.refresh();
            }
        }
    }

    FileDialog {
        id: fileDialog
        title: "Choose source file"
        fileMode: FileDialog.OpenFile
        currentFolder: StandardPaths.writableLocation(StandardPaths.HomeLocation)
        nameFilters: [
            "Disk images (*.qcow2 *.img *.raw *.iso)",
            "All files (*)"
        ]
        onAccepted: {
            const p = selectedFile.toString().replace(/^file:\/\//, "");
            sourceField.text = p;
            // Derive a sensible default volume name from the basename.
            if (nameField.text.length === 0) {
                nameField.text = p.split("/").pop();
            }
        }
    }

    onAccepted: {
        if (sourceField.text.length === 0 || nameField.text.length === 0
            || poolCombo.currentIndex < 0) {
            return;
        }
        StorageController.uploadVolume(
            AppController.currentUri,
            AppController.poolUuids[poolCombo.currentIndex],
            sourceField.text,
            nameField.text
        );
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Label {
            text: "Stream a local file into a libvirt storage pool as a new volume. The upload uses the libvirt stream API, so the pool does not need to be on the same filesystem as the source."
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        Kirigami.FormLayout {
            Layout.fillWidth: true

            ComboBox {
                id: poolCombo
                Kirigami.FormData.label: "Target pool:"
                model: AppController.poolNames
                enabled: !StorageController.running
                Layout.fillWidth: true
            }

            RowLayout {
                Kirigami.FormData.label: "Source file:"
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                TextField {
                    id: sourceField
                    placeholderText: "/path/to/image.qcow2"
                    enabled: !StorageController.running
                    Layout.fillWidth: true
                }
                Button {
                    text: "Browse…"
                    icon.name: "document-open"
                    enabled: !StorageController.running
                    onClicked: fileDialog.open()
                }
            }

            TextField {
                id: nameField
                Kirigami.FormData.label: "Volume name:"
                placeholderText: "mydisk.qcow2"
                enabled: !StorageController.running
                Layout.fillWidth: true
            }
        }

        Label {
            text: "Tip: end the volume name with .qcow2 to create a qcow2 volume, otherwise it will be raw."
            wrapMode: Text.WordWrap
            color: Kirigami.Theme.disabledTextColor
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            Layout.fillWidth: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            visible: StorageController.running || StorageController.progress > 0

            ProgressBar {
                Layout.fillWidth: true
                from: 0
                to: 1
                value: StorageController.progress
            }

            RowLayout {
                Layout.fillWidth: true

                Label {
                    text: StorageController.statusMessage
                    color: Kirigami.Theme.disabledTextColor
                    elide: Text.ElideMiddle
                    Layout.fillWidth: true
                }

                Label {
                    text: Math.round(StorageController.progress * 100) + "%"
                    color: Kirigami.Theme.disabledTextColor
                }
            }
        }

        Label {
            text: StorageController.lastResult.length > 0
                ? "Uploaded: " + StorageController.lastResult
                : ""
            color: Kirigami.Theme.positiveTextColor
            wrapMode: Text.WordWrap
            visible: StorageController.lastResult.length > 0 && StorageController.lastError.length === 0
            Layout.fillWidth: true
        }

        Label {
            text: StorageController.lastError
            color: Kirigami.Theme.negativeTextColor
            wrapMode: Text.WordWrap
            visible: StorageController.lastError.length > 0
            Layout.fillWidth: true
        }
    }
}
