// Phase 3: Create storage pool dialog.
//
// Libvirt supports many pool backends; this dialog exposes the ones
// the backend's build_pool_xml handles: dir, fs, netfs, logical, iscsi,
// disk. Fields that don't apply to the selected type stay hidden to
// keep the form focused — the backend ignores empty fields anyway.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Dialog {
    id: root
    title: "Create storage pool"
    standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 30

    readonly property string poolType: typeCombo.currentValue
    property bool targetEdited: false

    function defaultTargetPath() {
        if (poolType !== "dir") {
            return "";
        }
        const trimmedName = nameField.text.trim();
        if (trimmedName.length === 0 || trimmedName === "default") {
            return "/var/lib/libvirt/images";
        }
        return "/var/lib/libvirt/images/" + trimmedName;
    }

    function syncDefaultTargetPath(force) {
        if (poolType !== "dir") {
            return;
        }
        if (force || !targetEdited || targetField.text.length === 0) {
            targetField.text = defaultTargetPath();
            targetEdited = false;
        }
    }

    onOpened: {
        if (nameField.text.length === 0) {
            nameField.text = "default";
        }
        syncDefaultTargetPath(true);
    }

    onAccepted: {
        AppController.createPool(
            nameField.text,
            poolType,
            targetField.text,
            deviceField.text,
            hostField.text,
            dirField.text,
            sourceNameField.text,
            formatField.text
        );
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Kirigami.FormLayout {
            Layout.fillWidth: true

            TextField {
                id: nameField
                Kirigami.FormData.label: "Name:"
                placeholderText: "default"
                Layout.fillWidth: true
                onTextEdited: root.syncDefaultTargetPath(false)
            }

            ComboBox {
                id: typeCombo
                Kirigami.FormData.label: "Type:"
                textRole: "label"
                valueRole: "value"
                model: [
                    { label: "Directory",       value: "dir" },
                    { label: "Filesystem",      value: "fs" },
                    { label: "Network FS",      value: "netfs" },
                    { label: "LVM (logical)",   value: "logical" },
                    { label: "iSCSI",           value: "iscsi" },
                    { label: "Disk",            value: "disk" }
                ]
                currentIndex: 0
                onActivated: root.syncDefaultTargetPath(true)
            }

            TextField {
                id: targetField
                Kirigami.FormData.label: "Target path:"
                placeholderText: root.defaultTargetPath()
                Layout.fillWidth: true
                onTextEdited: root.targetEdited = true
            }

            // fs / iscsi / disk: block device. Also logical VG device.
            TextField {
                id: deviceField
                Kirigami.FormData.label: "Source device:"
                placeholderText: "/dev/sdb1 or iqn.2024-01.example:target"
                Layout.fillWidth: true
                visible: poolType === "fs" || poolType === "logical" ||
                         poolType === "iscsi" || poolType === "disk"
                Kirigami.FormData.labelAlignment: Qt.AlignVCenter
            }

            // netfs / iscsi: remote host.
            TextField {
                id: hostField
                Kirigami.FormData.label: "Source host:"
                placeholderText: "nfs.example.com"
                Layout.fillWidth: true
                visible: poolType === "netfs" || poolType === "iscsi"
            }

            // netfs: remote share path.
            TextField {
                id: dirField
                Kirigami.FormData.label: "Source dir:"
                placeholderText: "/exports/vms"
                Layout.fillWidth: true
                visible: poolType === "netfs"
            }

            // logical: VG name.
            TextField {
                id: sourceNameField
                Kirigami.FormData.label: "Source name:"
                placeholderText: "volume-group"
                Layout.fillWidth: true
                visible: poolType === "logical"
            }

            // fs / netfs / disk: format string (ext4, nfs, dos, etc.).
            TextField {
                id: formatField
                Kirigami.FormData.label: "Source format:"
                placeholderText: "ext4, nfs, dos, gpt..."
                Layout.fillWidth: true
                visible: poolType === "fs" || poolType === "netfs" || poolType === "disk"
            }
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
