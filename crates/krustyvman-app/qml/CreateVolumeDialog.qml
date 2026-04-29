// Phase 3: Create empty volume in a pool.
//
// Fast synchronous operation on the bridge thread — libvirt's
// StorageVol::create_xml just allocates metadata + a sparse file, so
// no worker thread or progress UI is needed.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Dialog {
    id: root
    property string initialPoolUuid: ""

    title: "Create volume"
    standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 30

    onVisibleChanged: {
        if (visible) {
            AppController.refresh();
            nameField.text = "";
            sizeSpin.value = 20;
            if (initialPoolUuid.length > 0) {
                const idx = AppController.poolUuids.indexOf(initialPoolUuid);
                if (idx >= 0) {
                    poolCombo.currentIndex = idx;
                }
            }
        }
    }

    onAccepted: {
        if (nameField.text.length === 0 || poolCombo.currentIndex < 0) {
            return;
        }
        StorageController.createVolume(
            AppController.currentUri,
            AppController.poolUuids[poolCombo.currentIndex],
            nameField.text,
            sizeSpin.value,
            formatCombo.currentValue
        );
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Kirigami.FormLayout {
            Layout.fillWidth: true

            ComboBox {
                id: poolCombo
                Kirigami.FormData.label: "Target pool:"
                model: AppController.poolNames
                Layout.fillWidth: true
            }

            TextField {
                id: nameField
                Kirigami.FormData.label: "Volume name:"
                placeholderText: "mydisk.qcow2"
                Layout.fillWidth: true
            }

            ComboBox {
                id: formatCombo
                Kirigami.FormData.label: "Format:"
                textRole: "label"
                valueRole: "value"
                model: [
                    { label: "qcow2", value: "qcow2" },
                    { label: "raw",   value: "raw" }
                ]
                currentIndex: 0
            }

            SpinBox {
                id: sizeSpin
                Kirigami.FormData.label: "Size (GiB):"
                from: 1
                to: 16384
                value: 20
                editable: true
            }
        }

        Label {
            text: StorageController.lastResult.length > 0 && StorageController.lastError.length === 0
                ? "Created: " + StorageController.lastResult
                : ""
            color: Kirigami.Theme.positiveTextColor
            wrapMode: Text.WordWrap
            visible: text.length > 0
            Layout.fillWidth: true
        }

        Label {
            visible: StorageController.lastError.length > 0
            text: StorageController.lastError
            color: Kirigami.Theme.negativeTextColor
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }
}
