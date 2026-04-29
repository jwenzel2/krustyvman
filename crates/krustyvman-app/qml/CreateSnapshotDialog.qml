// Phase 3: Create snapshot dialog.
//
// Wraps Snapshots.create(name, description) with a proper form layout.
// The Snapshots singleton is already bound to the current VM via
// `loadFor(uri, uuid)` — calling `create` just uses that context and
// reloads the list on the Rust side, so no plumbing is needed here.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Dialog {
    id: root
    title: "Create snapshot"
    standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 28

    onVisibleChanged: {
        if (visible) {
            nameField.text = "";
            descField.text = "";
            nameField.forceActiveFocus();
        }
    }

    onAccepted: {
        const name = nameField.text.trim();
        if (name.length === 0) {
            return;
        }
        Snapshots.create(name, descField.text);
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Label {
            text: "Capture a point-in-time snapshot of " + (VmDetails.name.length > 0 ? VmDetails.name : "this VM") + ". The VM does not need to be shut off."
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        Kirigami.FormLayout {
            Layout.fillWidth: true

            TextField {
                id: nameField
                Kirigami.FormData.label: "Name:"
                placeholderText: "snapshot-1"
                Layout.fillWidth: true
            }

            TextField {
                id: descField
                Kirigami.FormData.label: "Description:"
                placeholderText: "(optional)"
                Layout.fillWidth: true
            }
        }

        Label {
            visible: Snapshots.lastError.length > 0
            text: Snapshots.lastError
            color: Kirigami.Theme.negativeTextColor
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
    }
}
