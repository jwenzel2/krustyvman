// Phase 3: Rename VM dialog.
//
// Libvirt has no in-place rename — `domain::rename_domain` undefines the
// domain and redefines it under a new <name>. The UUID is preserved, so
// VmDetailsPage can stay open; we just reload it after the rename so the
// title + name field refresh.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.PromptDialog {
    id: root
    title: "Rename virtual machine"
    subtitle: "The VM must be shut off to be renamed. Its UUID is preserved."
    standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel

    onVisibleChanged: {
        if (visible) {
            nameField.text = VmDetails.name;
            nameField.selectAll();
            nameField.forceActiveFocus();
        }
    }

    onAccepted: {
        const trimmed = nameField.text.trim();
        if (trimmed.length === 0 || trimmed === VmDetails.name) {
            return;
        }
        AppController.renameVm(VmDetails.uuid, trimmed);
        // UUID is unchanged; reload details so the title + name field refresh.
        VmDetails.loadFromUuid(AppController.currentUri, VmDetails.uuid);
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Kirigami.FormLayout {
            Layout.fillWidth: true

            TextField {
                id: nameField
                Kirigami.FormData.label: "New name:"
                Layout.fillWidth: true
            }
        }

        Label {
            visible: VmDetails.lastError.length > 0
            text: VmDetails.lastError
            color: Kirigami.Theme.negativeTextColor
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }
}
