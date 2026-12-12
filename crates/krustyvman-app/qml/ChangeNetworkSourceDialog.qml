// Phase 3: Change NIC source dialog.
//
// Per-NIC dialog that rewrites a single <interface>'s source (keeping
// its MAC, model, etc. intact). The NIC is identified by its MAC; QML
// sets `mac` on the dialog instance before calling open(). The source
// type dropdown switches the suggestions combo between libvirt virtual
// networks and free-text (bridge device / macvtap device).

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Dialog {
    id: root
    property string mac: ""

    title: "Change NIC source"
    standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 30

    Component.onCompleted: AppController.refresh()

    onAccepted: {
        if (mac.length === 0) {
            return;
        }
        const value = sourceCombo.editable && sourceCombo.editText.length > 0
            ? sourceCombo.editText
            : sourceCombo.currentText;
        VmDetails.changeNetworkSource(
            AppController.currentUri,
            mac,
            typeCombo.currentValue,
            value
        );
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Label {
            text: "NIC: " + (root.mac.length > 0 ? root.mac : "(no MAC)")
            font.family: "monospace"
            color: Kirigami.Theme.disabledTextColor
            Layout.fillWidth: true
        }

        Kirigami.FormLayout {
            Layout.fillWidth: true

            ComboBox {
                id: typeCombo
                Kirigami.FormData.label: "Source type:"
                textRole: "label"
                valueRole: "value"
                model: [
                    { label: "Virtual network", value: "network" },
                    { label: "Bridge",          value: "bridge" },
                    { label: "Macvtap",         value: "macvtap" }
                ]
                currentIndex: 0
            }

            ComboBox {
                id: sourceCombo
                Kirigami.FormData.label: "Source:"
                editable: typeCombo.currentValue !== "network"
                // Virtual networks come from AppController.netNames; for
                // bridge/macvtap the user types the host device name.
                model: typeCombo.currentValue === "network" ? AppController.netNames : []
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
