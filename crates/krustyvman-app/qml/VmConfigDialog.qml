// Phase 3: VM general config dialog.
//
// Edits vCPUs, memory, and CPU mode / model for the currently loaded
// VmDetails. Values are pre-filled from VmDetails on open. Calls
// VmDetails.applyConfig(...) on accept, which get→mutate→redefine the
// domain XML and reloads the parsed details on success.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Dialog {
    id: root
    title: "VM configuration"
    standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 30

    readonly property var cpuModes: [
        { value: "host-passthrough", label: "Host Passthrough" },
        { value: "host-model",       label: "Host Model" },
        { value: "custom",           label: "Custom" }
    ]

    onVisibleChanged: {
        if (visible) {
            vcpuSpin.value = Math.max(1, VmDetails.vcpus);
            memorySpin.value = Math.max(128, Math.round(VmDetails.memoryKib / 1024));

            // Pre-select current CPU mode.
            let idx = 0;
            for (let i = 0; i < cpuModes.length; i++) {
                if (cpuModes[i].value === VmDetails.cpuMode) { idx = i; break; }
            }
            cpuModeCombo.currentIndex = idx;
            cpuModelField.text = VmDetails.cpuModel;
        }
    }

    onAccepted: {
        VmDetails.applyConfig(
            AppController.currentUri,
            vcpuSpin.value,
            memorySpin.value,
            cpuModeCombo.currentValue,
            cpuModeCombo.currentValue === "custom" ? cpuModelField.text.trim() : ""
        );
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Label {
            text: "Changes apply to the persistent domain definition. A running VM must be restarted for them to take effect."
            wrapMode: Text.WordWrap
            color: Kirigami.Theme.disabledTextColor
            Layout.fillWidth: true
        }

        Kirigami.FormLayout {
            Layout.fillWidth: true

            SpinBox {
                id: vcpuSpin
                Kirigami.FormData.label: "vCPUs:"
                from: 1
                to: 256
                value: 1
                editable: true
            }

            SpinBox {
                id: memorySpin
                Kirigami.FormData.label: "Memory (MiB):"
                from: 128
                to: 1048576
                stepSize: 128
                value: 1024
                editable: true
            }

            ComboBox {
                id: cpuModeCombo
                Kirigami.FormData.label: "CPU mode:"
                textRole: "label"
                valueRole: "value"
                model: cpuModes
                currentIndex: 0
                Layout.fillWidth: true
            }

            TextField {
                id: cpuModelField
                Kirigami.FormData.label: "CPU model:"
                placeholderText: "qemu64"
                enabled: cpuModeCombo.currentValue === "custom"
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
