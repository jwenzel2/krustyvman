import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.AbstractCard {
    id: root

    property alias content: body.data
    property string title: ""
    property string subtitle: ""
    property string iconName: ""
    property var headerActions: []

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing

            Kirigami.Icon {
                visible: root.iconName.length > 0
                source: root.iconName
                implicitWidth: Kirigami.Units.iconSizes.smallMedium
                implicitHeight: implicitWidth
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Kirigami.Heading {
                    visible: root.title.length > 0
                    text: root.title
                    level: 3
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }

                Label {
                    visible: root.subtitle.length > 0
                    text: root.subtitle
                    opacity: 0.68
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
            }

            Repeater {
                model: root.headerActions

                delegate: Button {
                    required property var modelData
                    text: modelData.text || ""
                    icon.name: modelData.iconName || ""
                    enabled: modelData.enabled === undefined ? true : modelData.enabled
                    onClicked: {
                        if (modelData.onTriggered) {
                            modelData.onTriggered();
                        }
                    }
                }
            }
        }

        ColumnLayout {
            id: body
            spacing: Kirigami.Units.smallSpacing
            Layout.fillWidth: true
        }
    }
}
