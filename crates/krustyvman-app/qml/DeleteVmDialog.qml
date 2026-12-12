import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Dialog {
    id: root
    title: "Delete virtual machine"
    standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 32

    onVisibleChanged: {
        if (visible) {
            storageCheck.checked = false;
        }
    }

    onAccepted: {
        const uuid = VmDetails.uuid;
        if (uuid.length === 0) {
            return;
        }
        AppController.deleteVm(uuid, storageCheck.checked);
        if (AppController.lastError.length === 0) {
            applicationWindow().pageStack.pop();
        }
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Label {
            text: "Permanently delete \"" + VmDetails.name + "\"? If the VM is running it will be forcibly stopped first. This cannot be undone."
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        CheckBox {
            id: storageCheck
            text: "Also delete associated disk images"
        }

        Label {
            visible: storageCheck.checked
            text: "All non-cdrom disk volumes attached to this VM will be removed from their storage pools."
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
