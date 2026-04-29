import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Rectangle {
    id: root

    property string title: ""
    property string value: ""
    property string detail: ""
    property string iconName: "computer"
    property bool emphasized: false
    readonly property int contentPadding: Kirigami.Units.largeSpacing

    radius: Kirigami.Units.largeSpacing
    color: emphasized
        ? Qt.rgba(
            Kirigami.Theme.highlightColor.r,
            Kirigami.Theme.highlightColor.g,
            Kirigami.Theme.highlightColor.b,
            0.12
        )
        : Qt.rgba(
            Kirigami.Theme.backgroundColor.r,
            Kirigami.Theme.backgroundColor.g,
            Kirigami.Theme.backgroundColor.b,
            0.8
        )
    border.width: 1
    border.color: emphasized
        ? Qt.rgba(
            Kirigami.Theme.highlightColor.r,
            Kirigami.Theme.highlightColor.g,
            Kirigami.Theme.highlightColor.b,
            0.28
        )
        : Qt.rgba(
            Kirigami.Theme.textColor.r,
            Kirigami.Theme.textColor.g,
            Kirigami.Theme.textColor.b,
            0.08
        )
    implicitWidth: Math.max(Kirigami.Units.gridUnit * 9, contentColumn.implicitWidth + root.contentPadding * 2)
    implicitHeight: Math.max(Kirigami.Units.gridUnit * 6, contentColumn.implicitHeight + root.contentPadding * 2)
    Layout.preferredWidth: implicitWidth
    Layout.preferredHeight: implicitHeight

    ColumnLayout {
        id: contentColumn
        anchors.fill: parent
        anchors.margins: root.contentPadding
        spacing: Kirigami.Units.smallSpacing

        Kirigami.Icon {
            source: root.iconName
            implicitWidth: Kirigami.Units.iconSizes.smallMedium
            implicitHeight: implicitWidth
            color: root.emphasized ? Kirigami.Theme.highlightColor : Kirigami.Theme.textColor
        }

        Label {
            text: root.title
            opacity: 0.68
            font.pixelSize: Kirigami.Units.gridUnit * 0.75
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
        }

        Kirigami.Heading {
            text: root.value
            level: 2
            Layout.fillWidth: true
            elide: Text.ElideRight
        }

        Label {
            text: root.detail
            visible: text.length > 0
            opacity: 0.72
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
            maximumLineCount: 2
            elide: Text.ElideRight
            font.pixelSize: Kirigami.Units.gridUnit * 0.72
        }
    }
}
