// Phase 3: Restore VM dialog.
//
// Unpacks a tar archive produced by BackupVmDialog, copies the disks to
// the pool at their original locations, and defines the VM from the
// archived domain XML. Binds to the same BackupController singleton as
// backup — only one operation in flight at a time. On success, kicks off
// an AppController.refresh() so the new VM appears in the list.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Dialog {
    id: root
    title: "Restore virtual machine"
    standardButtons: BackupController.running ? Kirigami.Dialog.Cancel : (Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel)
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 34
    closePolicy: BackupController.running ? Popup.NoAutoClose : (Popup.CloseOnEscape | Popup.CloseOnPressOutside)

    // When a restore completes successfully, refresh so the new VM shows
    // up in the list. Guard on `running` falling to false and a
    // non-empty lastResult (the new VM name).
    Connections {
        target: BackupController
        function onRunningChanged() {
            if (!BackupController.running && BackupController.lastResult.length > 0
                && BackupController.lastError.length === 0) {
                AppController.refresh();
            }
        }
    }

    onAccepted: {
        if (archiveField.text.length === 0) {
            return;
        }
        BackupController.restore(
            AppController.currentUri,
            archiveField.text
        );
    }

    FileDialog {
        id: fileDialog
        title: "Choose backup archive"
        fileMode: FileDialog.OpenFile
        currentFolder: StandardPaths.writableLocation(StandardPaths.HomeLocation)
        nameFilters: ["Tar archives (*.tar)", "All files (*)"]
        onAccepted: archiveField.text = selectedFile.toString().replace(/^file:\/\//, "")
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Label {
            text: "Restore a VM from a tar archive. Disks are copied back to their original paths and the domain is redefined from the archived XML."
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        Kirigami.FormLayout {
            Layout.fillWidth: true

            RowLayout {
                Kirigami.FormData.label: "Archive:"
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                TextField {
                    id: archiveField
                    placeholderText: "/path/to/backup.tar"
                    enabled: !BackupController.running
                    Layout.fillWidth: true
                }
                Button {
                    text: "Browse…"
                    icon.name: "document-open"
                    enabled: !BackupController.running
                    onClicked: fileDialog.open()
                }
            }
        }

        ProgressBar {
            Layout.fillWidth: true
            from: 0
            to: 1
            value: BackupController.progress
            visible: BackupController.running || BackupController.progress > 0
        }

        Label {
            text: BackupController.statusMessage
            color: Kirigami.Theme.disabledTextColor
            wrapMode: Text.WordWrap
            visible: BackupController.statusMessage.length > 0
            Layout.fillWidth: true
        }

        Label {
            text: BackupController.lastResult.length > 0 ? "Restored: " + BackupController.lastResult : ""
            color: Kirigami.Theme.positiveTextColor
            wrapMode: Text.WordWrap
            visible: BackupController.lastResult.length > 0 && BackupController.lastError.length === 0
            Layout.fillWidth: true
        }

        Label {
            text: BackupController.lastError
            color: Kirigami.Theme.negativeTextColor
            wrapMode: Text.WordWrap
            visible: BackupController.lastError.length > 0
            Layout.fillWidth: true
        }
    }
}
