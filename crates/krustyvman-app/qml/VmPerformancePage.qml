// Phase 3: Per-VM performance charts (CPU, memory, disk, network).
//
// Binds to the PerfSeries QML singleton. VmDetailsPage's "Performance"
// action calls PerfSeries.startPolling(uri, uuid, disks, ifaces) before
// pushing this page. We call stopPolling() on destruction so the
// worker thread exits when the user leaves the page.
//
// Each chart is rebuilt from the rolling QStringList on every update:
// the lists are small (≤60 samples) so clearing + re-appending the
// QtCharts LineSeries is cheap and sidesteps the need to diff.

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtCharts
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.ScrollablePage {
    id: root
    title: "Performance — " + (VmDetails.name.length > 0 ? VmDetails.name : "VM")

    // Helper: format bytes/sec as a human-readable string.
    function fmtBps(v) {
        if (v < 1024) return v.toFixed(0) + " B/s";
        if (v < 1024 * 1024) return (v / 1024).toFixed(1) + " KiB/s";
        if (v < 1024 * 1024 * 1024) return (v / (1024 * 1024)).toFixed(1) + " MiB/s";
        return (v / (1024 * 1024 * 1024)).toFixed(2) + " GiB/s";
    }

    // Helper: rebuild a LineSeries from a QStringList of stringified floats.
    function rebuildSeries(line, data, axisX, axisY) {
        line.clear();
        var maxY = 0;
        for (var i = 0; i < data.length; i++) {
            var v = parseFloat(data[i]);
            if (isNaN(v)) v = 0;
            line.append(i, v);
            if (v > maxY) maxY = v;
        }
        if (axisX) {
            axisX.min = 0;
            axisX.max = Math.max(1, data.length - 1);
        }
        if (axisY && axisY.autoFit === true) {
            axisY.max = Math.max(1, maxY * 1.1);
        }
    }

    Component.onDestruction: PerfSeries.stopPolling()

    actions: [
        Kirigami.Action {
            text: PerfSeries.polling ? "Pause" : "Resume"
            icon.name: PerfSeries.polling ? "media-playback-pause" : "media-playback-start"
            onTriggered: {
                if (PerfSeries.polling) {
                    PerfSeries.stopPolling();
                } else {
                    PerfSeries.startPolling(
                        AppController.currentUri,
                        VmDetails.uuid,
                        VmDetails.diskTargets,
                        VmDetails.netMacs
                    );
                }
            }
        },
        Kirigami.Action {
            text: "Clear"
            icon.name: "edit-clear-all"
            onTriggered: PerfSeries.clear()
        }
    ]

    header: Kirigami.InlineMessage {
        visible: PerfSeries.lastError.length > 0
        type: Kirigami.MessageType.Warning
        text: PerfSeries.lastError
        position: Kirigami.InlineMessage.Position.Header
        Layout.fillWidth: true
        actions: [
            Kirigami.Action {
                text: "Dismiss"
                icon.name: "dialog-close"
                onTriggered: PerfSeries.lastError = ""
            }
        ]
    }

    ColumnLayout {
        spacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true

        // Headline numbers.
        Kirigami.FormLayout {
            Layout.fillWidth: true

            Label {
                Kirigami.FormData.label: "CPU:"
                text: PerfSeries.cpuPercentLatest.toFixed(1) + " %"
            }
            Label {
                Kirigami.FormData.label: "Memory:"
                text: PerfSeries.memUsedMibLatest.toFixed(0) + " / " +
                      PerfSeries.memTotalMibLatest.toFixed(0) + " MiB  (" +
                      PerfSeries.memUsedPercentLatest.toFixed(1) + " %)"
            }
            Label {
                Kirigami.FormData.label: "Disk read:"
                text: fmtBps(PerfSeries.diskReadBpsLatest)
            }
            Label {
                Kirigami.FormData.label: "Disk write:"
                text: fmtBps(PerfSeries.diskWriteBpsLatest)
            }
            Label {
                Kirigami.FormData.label: "Net RX:"
                text: fmtBps(PerfSeries.netRxBpsLatest)
            }
            Label {
                Kirigami.FormData.label: "Net TX:"
                text: fmtBps(PerfSeries.netTxBpsLatest)
            }
        }

        // CPU chart (0..100 %).
        ChartView {
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 10
            title: "CPU %"
            antialiasing: true
            legend.visible: false
            backgroundRoundness: 0

            ValueAxis { id: cpuAxisX; labelFormat: ""; gridVisible: false; visible: false }
            ValueAxis { id: cpuAxisY; min: 0; max: 100; labelFormat: "%.0f" }

            LineSeries {
                id: cpuLine
                axisX: cpuAxisX
                axisY: cpuAxisY
                name: "CPU"
            }

            Connections {
                target: PerfSeries
                function onCpuSeriesChanged() {
                    rebuildSeries(cpuLine, PerfSeries.cpuSeries, cpuAxisX, cpuAxisY);
                }
            }
        }

        // Memory chart (0..100 %).
        ChartView {
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 10
            title: "Memory %"
            antialiasing: true
            legend.visible: false
            backgroundRoundness: 0

            ValueAxis { id: memAxisX; labelFormat: ""; gridVisible: false; visible: false }
            ValueAxis { id: memAxisY; min: 0; max: 100; labelFormat: "%.0f" }

            LineSeries {
                id: memLine
                axisX: memAxisX
                axisY: memAxisY
                name: "Memory"
            }

            Connections {
                target: PerfSeries
                function onMemUsedPercentSeriesChanged() {
                    rebuildSeries(memLine, PerfSeries.memUsedPercentSeries, memAxisX, memAxisY);
                }
            }
        }

        // Disk I/O chart — read + write overlaid, auto-scaled.
        ChartView {
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 10
            title: "Disk I/O (B/s)"
            antialiasing: true
            legend.alignment: Qt.AlignBottom
            backgroundRoundness: 0

            ValueAxis { id: diskAxisX; labelFormat: ""; gridVisible: false; visible: false }
            ValueAxis {
                id: diskAxisY
                min: 0
                max: 1
                labelFormat: "%.0f"
                property bool autoFit: true
            }

            LineSeries {
                id: diskReadLine
                axisX: diskAxisX
                axisY: diskAxisY
                name: "Read"
            }
            LineSeries {
                id: diskWriteLine
                axisX: diskAxisX
                axisY: diskAxisY
                name: "Write"
            }

            Connections {
                target: PerfSeries
                function onDiskReadSeriesChanged() {
                    rebuildSeries(diskReadLine, PerfSeries.diskReadSeries, diskAxisX, diskAxisY);
                }
                function onDiskWriteSeriesChanged() {
                    rebuildSeries(diskWriteLine, PerfSeries.diskWriteSeries, diskAxisX, diskAxisY);
                }
            }
        }

        // Network chart — rx + tx overlaid, auto-scaled.
        ChartView {
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 10
            title: "Network (B/s)"
            antialiasing: true
            legend.alignment: Qt.AlignBottom
            backgroundRoundness: 0

            ValueAxis { id: netAxisX; labelFormat: ""; gridVisible: false; visible: false }
            ValueAxis {
                id: netAxisY
                min: 0
                max: 1
                labelFormat: "%.0f"
                property bool autoFit: true
            }

            LineSeries {
                id: netRxLine
                axisX: netAxisX
                axisY: netAxisY
                name: "RX"
            }
            LineSeries {
                id: netTxLine
                axisX: netAxisX
                axisY: netAxisY
                name: "TX"
            }

            Connections {
                target: PerfSeries
                function onNetRxSeriesChanged() {
                    rebuildSeries(netRxLine, PerfSeries.netRxSeries, netAxisX, netAxisY);
                }
                function onNetTxSeriesChanged() {
                    rebuildSeries(netTxLine, PerfSeries.netTxSeries, netAxisX, netAxisY);
                }
            }
        }
    }
}
