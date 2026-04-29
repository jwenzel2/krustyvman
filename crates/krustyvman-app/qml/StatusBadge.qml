import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Rectangle {
    id: root

    property string text: ""
    property string tone: "muted"
    property bool compact: false

    readonly property color accentColor: {
        switch (tone) {
        case "positive":
            return Kirigami.Theme.positiveTextColor;
        case "warning":
            return Kirigami.Theme.neutralTextColor;
        case "negative":
            return Kirigami.Theme.negativeTextColor;
        case "active":
            return Kirigami.Theme.highlightColor;
        default:
            return Kirigami.Theme.disabledTextColor;
        }
    }

    radius: height / 2
    color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, compact ? 0.18 : 0.14)
    border.width: 1
    border.color: Qt.rgba(accentColor.r, accentColor.g, accentColor.b, compact ? 0.32 : 0.24)
    implicitHeight: compact ? Kirigami.Units.gridUnit * 1.5 : Kirigami.Units.gridUnit * 1.8
    implicitWidth: badgeLabel.implicitWidth + Kirigami.Units.gridUnit * (compact ? 1.1 : 1.5)

    Label {
        id: badgeLabel
        anchors.centerIn: parent
        text: root.text
        color: root.accentColor
        font.bold: true
        font.pixelSize: compact ? Kirigami.Units.gridUnit * 0.72 : Kirigami.Units.gridUnit * 0.8
    }
}
