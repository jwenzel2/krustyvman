// Phase 3: Clone VM dialog.
//
// Creates a new shutoff VM from an existing one. Full clone uses
// `qemu-img convert` to copy each disk; linked clone uses `qemu-img
// create -b` to make a qcow2 overlay with the original as backing. VM
// must be shutoff. The new disks are named after the new VM and placed
// alongside the originals (see derive_clone_path in the backend).

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Dialog {
    id: root
    title: "Clone virtual machine"
    standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 32

    onVisibleChanged: {
        if (visible) {
            nameField.text = VmDetails.name + "-clone";
            nameField.forceActiveFocus();
            nameField.selectAll();
        }
    }

    onAccepted: {
        const trimmed = nameField.text.trim();
        if (trimmed.length === 0 || trimmed === VmDetails.name) {
            return;
        }
        AppController.cloneVm(VmDetails.uuid, trimmed, fullCheck.checked);
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Label {
            text: "Clone \"" + VmDetails.name + "\" into a new shutoff VM. The source must already be shut off."
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        Kirigami.FormLayout {
            Layout.fillWidth: true

            TextField {
                id: nameField
                Kirigami.FormData.label: "New name:"
                Layout.fillWidth: true
            }

            CheckBox {
                id: fullCheck
                Kirigami.FormData.label: "Mode:"
                text: "Full clone (copy disk images)"
                checked: false
            }
        }

        Label {
            text: fullCheck.checked
                ? "Each disk will be copied with qemu-img convert. Uses more space but is fully independent of the source."
                : "Linked clone: new qcow2 overlays reference the source disks as backing stores. Fast and space-efficient, but the source must not be deleted or modified."
            wrapMode: Text.WordWrap
            color: Kirigami.Theme.disabledTextColor
            Layout.fillWidth: true
        }

        Label {
            visible: AppController.lastError.length > 0
            text: AppController.lastError
            color: Kirigami.Theme.negativeTextColor
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }
}
