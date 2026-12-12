// Phase 3: Backup VM dialog.
//
// Writes a .tar archive containing the domain XML + copies of each disk
// image. The dialog stays open for the duration of the backup, bound to
// BackupController.progress + statusMessage for live feedback. The
// BackupController singleton enforces single-in-flight, so reopening the
// dialog during a run is a no-op on the backend side.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Dialog {
    id: root
    title: "Back up virtual machine"
    standardButtons: BackupController.running ? Kirigami.Dialog.Cancel : (Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel)
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 34
    closePolicy: BackupController.running ? Popup.NoAutoClose : (Popup.CloseOnEscape | Popup.CloseOnPressOutside)

    onAccepted: {
        if (destField.text.length === 0) {
            return;
        }
        BackupController.backup(
            AppController.currentUri,
            VmDetails.uuid,
            destField.text
        );
    }

    FileDialog {
        id: fileDialog
        title: "Choose backup destination"
        fileMode: FileDialog.SaveFile
        currentFolder: StandardPaths.writableLocation(StandardPaths.HomeLocation)
        nameFilters: ["Tar archives (*.tar)", "All files (*)"]
        defaultSuffix: "tar"
        onAccepted: destField.text = selectedFile.toString().replace(/^file:\/\//, "")
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Label {
            text: "Back up \"" + VmDetails.name + "\" to a tar archive containing the domain XML plus copies of every attached disk image."
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        Kirigami.FormLayout {
            Layout.fillWidth: true

            RowLayout {
                Kirigami.FormData.label: "Destination:"
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                TextField {
                    id: destField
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
            text: BackupController.lastError
            color: Kirigami.Theme.negativeTextColor
            wrapMode: Text.WordWrap
            visible: BackupController.lastError.length > 0
            Layout.fillWidth: true
        }
    }
}
