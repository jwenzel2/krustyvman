// Phase 3: Raw domain XML editor.
//
// VmDetailsPage's "Edit XML" action calls VmDetails.loadXml(uri, uuid)
// and pushes this page. The Save action redefines the domain via
// virDomainDefineXML (through the backend), which on success refreshes
// the parsed details so the summary page reflects any config changes.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Page {
    id: root
    title: "XML — " + (VmDetails.name.length > 0 ? VmDetails.name : "VM")
    padding: 0

    actions: [
        Kirigami.Action {
            text: "Save"
            icon.name: "document-save"
            onTriggered: saveDialog.open()
        },
        Kirigami.Action {
            text: "Reload"
            icon.name: "view-refresh"
            onTriggered: {
                VmDetails.loadXml(AppController.currentUri, VmDetails.uuid);
                editor.text = VmDetails.rawXml;
            }
        }
    ]

    header: Kirigami.InlineMessage {
        visible: VmDetails.lastError.length > 0
        type: Kirigami.MessageType.Error
        text: VmDetails.lastError
        position: Kirigami.InlineMessage.Position.Header
        Layout.fillWidth: true
        actions: [
            Kirigami.Action {
                text: "Dismiss"
                icon.name: "dialog-close"
                onTriggered: VmDetails.lastError = ""
            }
        ]
    }

    // Seed the editor once when the bridge property lands. After that
    // the TextArea owns its own state — the user's in-progress edits
    // shouldn't be clobbered by background reloads.
    Connections {
        target: VmDetails
        function onRawXmlChanged() {
            if (editor.text !== VmDetails.rawXml) {
                editor.text = VmDetails.rawXml;
            }
        }
    }

    Component.onCompleted: {
        if (VmDetails.rawXml.length > 0) {
            editor.text = VmDetails.rawXml;
        }
    }

    ScrollView {
        anchors.fill: parent

        TextArea {
            id: editor
            font.family: "monospace"
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            wrapMode: TextEdit.NoWrap
            selectByMouse: true
            textFormat: TextEdit.PlainText
            placeholderText: "Loading domain XML…"
        }
    }

    Kirigami.PromptDialog {
        id: saveDialog
        title: "Save XML"
        subtitle: "Redefine the domain with the edited XML? Libvirt will validate the XML and reject invalid changes."
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: VmDetails.saveXml(AppController.currentUri, editor.text)
    }
}
