// Phase 3: Storage volume picker dialog.
//
// Reusable picker that lets the user choose an existing libvirt volume
// from one of the configured pools. Exposes `selectedPath` (and
// `selectedName`) as properties the caller reads in `onAccepted`. The
// volume list is populated via the Volumes QML singleton, which wraps
// `storage::list_pool_volumes` on the Rust side.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.Dialog {
    id: root
    title: "Pick a volume"
    parent: applicationWindow() ? applicationWindow().overlay : null
    standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
    padding: Kirigami.Units.largeSpacing
    preferredWidth: Kirigami.Units.gridUnit * 18
    preferredHeight: Kirigami.Units.gridUnit * 24

    // Read by the caller in onAccepted.
    property string selectedPath: ""
    property string selectedName: ""
    property string requiredSuffix: ""
    property string emptyText: "No volumes"
    property string emptyExplanation: "This pool has no volumes, or it is inactive."

    // Optional: caller may set this before open() to pre-select a pool.
    property string initialPoolUuid: ""

    onVisibleChanged: {
        if (visible) {
            selectedPath = "";
            selectedName = "";
            volumeList.currentIndex = -1;

            let idx = 0;
            if (initialPoolUuid.length > 0) {
                const found = AppController.poolUuids.indexOf(initialPoolUuid);
                if (found >= 0) idx = found;
            }
            if (poolCombo.count > 0) {
                poolCombo.currentIndex = idx;
                root.reloadVolumes();
            } else {
                Volumes.clear();
            }
        }
    }

    function reloadVolumes() {
        const uuid = AppController.poolUuids[poolCombo.currentIndex] || "";
        Volumes.loadFor(AppController.currentUri, uuid);
        volumeList.currentIndex = -1;
        selectedPath = "";
        selectedName = "";
    }

    function visibleVolumeCount() {
        let total = 0;
        for (let index = 0; index < Volumes.names.length; ++index) {
            if (requiredSuffix.length === 0
                || Volumes.names[index].toLowerCase().endsWith(requiredSuffix.toLowerCase())) {
                total += 1;
            }
        }
        return total;
    }

    ColumnLayout {
        width: parent ? parent.width : implicitWidth
        height: parent ? parent.height : implicitHeight
        spacing: Kirigami.Units.largeSpacing
        anchors.fill: parent

        Kirigami.FormLayout {
            Layout.fillWidth: true

            ComboBox {
                id: poolCombo
                Kirigami.FormData.label: "Pool:"
                model: AppController.poolNames
                Layout.fillWidth: true
                onActivated: root.reloadVolumes()
            }
        }

        Kirigami.Separator { Layout.fillWidth: true }

        Label {
            visible: Volumes.lastError.length > 0
            text: Volumes.lastError
            color: Kirigami.Theme.negativeTextColor
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        Kirigami.PlaceholderMessage {
            visible: root.visibleVolumeCount() === 0 && Volumes.lastError.length === 0
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.gridUnit
            icon.name: "drive-harddisk"
            text: root.emptyText
            explanation: root.emptyExplanation
        }

        ScrollView {
            id: volumeScroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: Kirigami.Units.gridUnit * 12
            visible: root.visibleVolumeCount() > 0
            clip: true
            contentWidth: availableWidth

            ListView {
                id: volumeList
                width: volumeScroll.availableWidth
                height: volumeScroll.availableHeight
                clip: true
                model: Volumes.names.length
                currentIndex: -1

                delegate: ItemDelegate {
                    readonly property bool matchesSuffix: root.requiredSuffix.length === 0
                        || Volumes.names[index].toLowerCase().endsWith(root.requiredSuffix.toLowerCase())
                    visible: matchesSuffix
                    height: matchesSuffix ? implicitHeight : 0
                    width: volumeList.width
                    highlighted: ListView.isCurrentItem
                    leftPadding: Kirigami.Units.smallSpacing
                    rightPadding: Kirigami.Units.smallSpacing
                    onClicked: {
                        volumeList.currentIndex = index;
                        root.selectedName = Volumes.names[index];
                        root.selectedPath = Volumes.paths[index];
                    }

                    contentItem: Column {
                        width: parent.width
                        spacing: 2
                        Label {
                            text: index < Volumes.names.length ? Volumes.names[index] : ""
                            width: parent.width
                            elide: Text.ElideRight
                        }
                        Label {
                            text: index < Volumes.paths.length ? Volumes.paths[index] : ""
                            width: parent.width
                            color: Kirigami.Theme.disabledTextColor
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            font.family: "monospace"
                            elide: Text.ElideMiddle
                        }
                        Label {
                            text: index < Volumes.subtitles.length ? Volumes.subtitles[index] : ""
                            width: parent.width
                            color: Kirigami.Theme.disabledTextColor
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
