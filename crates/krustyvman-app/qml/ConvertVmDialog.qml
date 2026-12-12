// Phase 3: Convert (import) VM dialog.
//
// Accepts .vmx / .ovf / .ova (VMware) or .vbox (VirtualBox). The first
// step is a scan — once complete, the detected config is shown read-only
// and the user chooses target settings: new name, storage pool, disk
// format, and a single NIC source applied to every interface. The
// backend runs on a worker thread; progress is bound to
// ConvertController.progress + statusMessage.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCore
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Dialog {
    id: root
    title: "Import virtual machine"
    // Only the Close button sits in standardButtons; the Import action is
    // a customFooterAction so it doesn't auto-close the dialog and we can
    // keep progress + errors visible until the user explicitly dismisses.
    standardButtons: Kirigami.Dialog.Close
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 38
    closePolicy: ConvertController.running ? Popup.NoAutoClose : (Popup.CloseOnEscape | Popup.CloseOnPressOutside)

    readonly property bool hasScan: ConvertController.sourceKind.length > 0

    customFooterActions: [
        Kirigami.Action {
            text: "Import"
            icon.name: "document-import"
            enabled: root.hasScan
                && !ConvertController.running
                && targetNameField.text.trim().length > 0
                && poolCombo.currentText.length > 0
            onTriggered: {
                ConvertController.convert(
                    AppController.currentUri,
                    targetNameField.text,
                    poolCombo.currentText,
                    formatCombo.currentValue,
                    netTypeCombo.currentValue,
                    netSourceCombo.editable ? (netSourceCombo.editText.length > 0 ? netSourceCombo.editText : netSourceCombo.currentText)
                                            : netSourceCombo.currentText
                );
            }
        }
    ]

    Component.onCompleted: AppController.refresh()

    // Clear leftover state every time the dialog is shown — but only
    // when no conversion is in flight, so reopening doesn't nuke live
    // progress if the user happens to trigger a re-show.
    onVisibleChanged: {
        if (visible && !ConvertController.running) {
            ConvertController.clear();
            targetNameField.text = "";
            pathField.text = "";
        }
    }

    // When a conversion finishes successfully, refresh the VM list.
    Connections {
        target: ConvertController
        function onRunningChanged() {
            if (!ConvertController.running && ConvertController.lastResult.length > 0
                && ConvertController.lastError.length === 0) {
                AppController.refresh();
            }
        }
        function onSourceKindChanged() {
            // Pre-fill target name with the detected name on a successful scan.
            if (ConvertController.sourceKind.length > 0 && targetNameField.text.length === 0) {
                targetNameField.text = ConvertController.detectedName;
            }
        }
    }

    FileDialog {
        id: fileDialog
        title: "Choose VM description file"
        fileMode: FileDialog.OpenFile
        currentFolder: StandardPaths.writableLocation(StandardPaths.HomeLocation)
        nameFilters: [
            "VM files (*.vmx *.ovf *.ova *.vbox)",
            "VMware (*.vmx *.ovf *.ova)",
            "VirtualBox (*.vbox)",
            "All files (*)"
        ]
        onAccepted: {
            const p = selectedFile.toString().replace(/^file:\/\//, "");
            pathField.text = p;
            ConvertController.scan(p);
        }
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        // ---- Source file picker ----
        Kirigami.FormLayout {
            Layout.fillWidth: true

            RowLayout {
                Kirigami.FormData.label: "Source file:"
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                TextField {
                    id: pathField
                    placeholderText: ".vmx / .ovf / .ova / .vbox"
                    enabled: !ConvertController.running
                    Layout.fillWidth: true
                    onEditingFinished: if (text.length > 0) ConvertController.scan(text)
                }
                Button {
                    text: "Browse…"
                    icon.name: "document-open"
                    enabled: !ConvertController.running
                    onClicked: fileDialog.open()
                }
            }
        }

        // ---- Detected config (read-only summary + disks/NICs) ----
        Kirigami.Separator { Layout.fillWidth: true; visible: hasScan }

        Kirigami.Heading {
            level: 4
            text: ConvertController.sourceKind === "virtualbox"
                ? "Detected VirtualBox VM"
                : "Detected VMware VM"
            visible: hasScan
        }

        Kirigami.FormLayout {
            Layout.fillWidth: true
            visible: hasScan

            Label {
                Kirigami.FormData.label: "Name:"
                text: ConvertController.detectedName
            }
            Label {
                Kirigami.FormData.label: "vCPUs / Memory:"
                text: ConvertController.vcpus + " / " + ConvertController.memoryMib + " MiB"
            }
            Label {
                Kirigami.FormData.label: "Firmware:"
                text: ConvertController.firmware
            }
            Label {
                Kirigami.FormData.label: "Guest OS:"
                text: ConvertController.guestOs.length > 0 ? ConvertController.guestOs : "(unknown)"
                opacity: ConvertController.guestOs.length > 0 ? 1.0 : 0.6
            }
        }

        Kirigami.Heading {
            level: 5
            text: "Disks (" + ConvertController.diskPaths.length + ")"
            visible: hasScan
        }
        Repeater {
            model: hasScan ? ConvertController.diskPaths.length : 0
            Label {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                text: ConvertController.diskBuses[index] + "  " + ConvertController.diskPaths[index]
                font.family: "monospace"
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                elide: Text.ElideMiddle
                color: Kirigami.Theme.disabledTextColor
            }
        }

        Kirigami.Heading {
            level: 5
            text: "Network interfaces (" + ConvertController.nicMacs.length + ")"
            visible: hasScan
        }
        Repeater {
            model: hasScan ? ConvertController.nicMacs.length : 0
            Label {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                text: {
                    const mac = ConvertController.nicMacs[index];
                    const macPart = mac.length > 0 ? mac : "(auto)";
                    return macPart + "  " + ConvertController.nicTypes[index] + " / " + ConvertController.nicAdapters[index];
                }
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                color: Kirigami.Theme.disabledTextColor
            }
        }

        // ---- Target settings ----
        Kirigami.Separator { Layout.fillWidth: true; visible: hasScan }

        Kirigami.FormLayout {
            Layout.fillWidth: true
            visible: hasScan

            TextField {
                id: targetNameField
                Kirigami.FormData.label: "Target name:"
                placeholderText: "New VM name"
                enabled: !ConvertController.running
                Layout.fillWidth: true
            }

            ComboBox {
                id: poolCombo
                Kirigami.FormData.label: "Storage pool:"
                model: AppController.poolNames
                enabled: !ConvertController.running
                Layout.fillWidth: true
            }

            ComboBox {
                id: formatCombo
                Kirigami.FormData.label: "Disk format:"
                textRole: "label"
                valueRole: "value"
                enabled: !ConvertController.running
                model: [
                    { label: "qcow2", value: "qcow2" },
                    { label: "raw",   value: "raw" }
                ]
                currentIndex: 0
            }

            ComboBox {
                id: netTypeCombo
                Kirigami.FormData.label: "NIC source type:"
                textRole: "label"
                valueRole: "value"
                enabled: !ConvertController.running
                model: [
                    { label: "Virtual network", value: "network" },
                    { label: "Bridge",          value: "bridge" },
                    { label: "Macvtap",         value: "macvtap" }
                ]
                currentIndex: 0
            }

            ComboBox {
                id: netSourceCombo
                Kirigami.FormData.label: "NIC source:"
                editable: true
                enabled: !ConvertController.running
                // Virtual networks come from AppController; for bridge /
                // macvtap the user types the device name.
                model: netTypeCombo.currentValue === "network" ? AppController.netNames : []
                Layout.fillWidth: true
            }
        }

        // ---- Progress + messages ----
        Kirigami.Separator {
            Layout.fillWidth: true
            visible: ConvertController.running || ConvertController.progress > 0
                || ConvertController.lastResult.length > 0 || ConvertController.lastError.length > 0
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            visible: ConvertController.running || ConvertController.progress > 0

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                BusyIndicator {
                    running: ConvertController.running
                    visible: ConvertController.running
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: Kirigami.Units.iconSizes.small
                }

                Label {
                    text: ConvertController.statusMessage.length > 0
                        ? ConvertController.statusMessage
                        : (ConvertController.running ? "Working…" : "")
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                Label {
                    text: Math.round(ConvertController.progress * 100) + "%"
                    color: Kirigami.Theme.disabledTextColor
                }
            }

            ProgressBar {
                Layout.fillWidth: true
                from: 0
                to: 1
                value: ConvertController.progress
                indeterminate: ConvertController.running && ConvertController.progress <= 0
            }
        }

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            type: Kirigami.MessageType.Positive
            text: ConvertController.lastResult.length > 0
                ? "Imported \"" + ConvertController.lastResult + "\" successfully."
                : ""
            visible: !ConvertController.running
                && ConvertController.lastResult.length > 0
                && ConvertController.lastError.length === 0
            showCloseButton: true
        }

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            type: Kirigami.MessageType.Error
            text: ConvertController.lastError
            visible: ConvertController.lastError.length > 0
            showCloseButton: true
        }
    }
}
