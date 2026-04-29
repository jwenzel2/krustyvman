import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import org.kde.kirigami as Kirigami
import io.github.krustyvman.Krustyvman

Kirigami.ScrollablePage {
    id: root
    title: VmDetails.name.length > 0 ? VmDetails.name : "Virtual Machine"

    readonly property int vmIndex: AppController.vmUuids.indexOf(VmDetails.uuid)
    readonly property string vmState: vmIndex >= 0 ? AppController.vmStates[vmIndex] : ""
    readonly property bool isRunning: vmState === "Running"
    readonly property bool isPaused: vmState === "Paused"
    readonly property bool isShutoff: vmState === "Shutoff"
    readonly property bool isSuspended: vmState === "Suspended"

    function stateTone(state) {
        switch (state) {
        case "Running":
            return "positive";
        case "Paused":
            return "warning";
        case "Crashed":
            return "negative";
        default:
            return "muted";
        }
    }

    actions: [
        Kirigami.Action {
            text: "Reload"
            icon.name: "view-refresh"
            onTriggered: VmDetails.loadFromUuid(AppController.currentUri, VmDetails.uuid)
        },
        Kirigami.Action {
            text: "Snapshots"
            icon.name: "camera-photo"
            enabled: VmDetails.uuid.length > 0
            onTriggered: {
                Snapshots.loadFor(AppController.currentUri, VmDetails.uuid);
                applicationWindow().pageStack.push("qrc:/qt/qml/io/github/krustyvman/Krustyvman/qml/VmSnapshotsPage.qml");
            }
        },
        Kirigami.Action {
            text: "Performance"
            icon.name: "utilities-system-monitor"
            enabled: VmDetails.uuid.length > 0
            onTriggered: {
                PerfSeries.startPolling(
                    AppController.currentUri,
                    VmDetails.uuid,
                    VmDetails.diskTargets,
                    VmDetails.netMacs
                );
                applicationWindow().pageStack.push("qrc:/qt/qml/io/github/krustyvman/Krustyvman/qml/VmPerformancePage.qml");
            }
        },
        Kirigami.Action {
            text: "Configure"
            icon.name: "configure"
            enabled: VmDetails.uuid.length > 0
            onTriggered: vmConfigDialog.open()
        },
        Kirigami.Action {
            text: "Edit XML"
            icon.name: "text-xml"
            enabled: VmDetails.uuid.length > 0
            onTriggered: {
                VmDetails.loadXml(AppController.currentUri, VmDetails.uuid);
                applicationWindow().pageStack.push("qrc:/qt/qml/io/github/krustyvman/Krustyvman/qml/VmXmlEditorPage.qml");
            }
        },
        Kirigami.Action {
            text: "Back up"
            icon.name: "document-save-as"
            enabled: VmDetails.uuid.length > 0 && !BackupController.running
            onTriggered: backupVmDialog.open()
        },
        Kirigami.Action {
            text: "Rename"
            icon.name: "edit-rename"
            enabled: VmDetails.uuid.length > 0 && isShutoff
            onTriggered: renameVmDialog.open()
        },
        Kirigami.Action {
            text: "Clone"
            icon.name: "edit-copy"
            enabled: VmDetails.uuid.length > 0 && isShutoff
            onTriggered: cloneVmDialog.open()
        },
        Kirigami.Action {
            text: "Delete"
            icon.name: "edit-delete"
            enabled: VmDetails.uuid.length > 0
            onTriggered: deleteVmDialog.open()
        }
    ]

    VmConfigDialog { id: vmConfigDialog }
    AddDiskDialog { id: addDiskDialog }
    AddNetworkDialog { id: addNetworkDialog }
    BackupVmDialog { id: backupVmDialog }
    RenameVmDialog { id: renameVmDialog }
    CloneVmDialog { id: cloneVmDialog }
    DeleteVmDialog { id: deleteVmDialog }
    ChangeNetworkSourceDialog { id: changeNicSourceDialog }
    AddHostDeviceDialog { id: addHostDeviceDialog }

    // --- Boot order editor ---
    Dialog {
        id: bootOrderDialog
        title: "Edit Boot Order"
        modal: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 420)
        standardButtons: Dialog.Ok | Dialog.Cancel
        property var devices: []
        onOpened: {
            devices = [];
            for (let i = 0; i < VmDetails.bootOrder.length; ++i) {
                const label = VmDetails.bootOrder[i];
                const key = label === "Hard Disk" ? "hd" : label === "CD-ROM" ? "cdrom" : label === "Network (PXE)" ? "network" : "fd";
                devices.push({ key: key, label: label, enabled: true });
            }
            // Add any missing devices
            const allDevs = [
                { key: "hd", label: "Hard Disk" },
                { key: "cdrom", label: "CD-ROM" },
                { key: "network", label: "Network (PXE)" },
                { key: "fd", label: "Floppy" }
            ];
            for (const d of allDevs) {
                if (!devices.find(e => e.key === d.key))
                    devices.push({ key: d.key, label: d.label, enabled: false });
            }
            bootDeviceModel.clear();
            for (const d of devices) bootDeviceModel.append(d);
        }
        onAccepted: {
            const keys = [];
            for (let i = 0; i < bootDeviceModel.count; ++i) {
                if (bootDeviceModel.get(i).enabled)
                    keys.push(bootDeviceModel.get(i).key);
            }
            VmDetails.applyBootOrder(AppController.currentUri, keys.join(","));
        }
        ColumnLayout {
            anchors.fill: parent
            spacing: 8
            Label { text: "Toggle and reorder boot devices:"; opacity: 0.7 }
            ListView {
                id: bootListView
                Layout.fillWidth: true
                Layout.preferredHeight: 180
                clip: true
                model: ListModel { id: bootDeviceModel }
                delegate: RowLayout {
                    width: bootListView.width
                    spacing: 8
                    CheckBox {
                        checked: model.enabled
                        onToggled: bootDeviceModel.setProperty(index, "enabled", checked)
                    }
                    Label { text: model.label; Layout.fillWidth: true }
                    Button {
                        text: "\u25B2"; enabled: index > 0; flat: true
                        onClicked: bootDeviceModel.move(index, index - 1, 1)
                    }
                    Button {
                        text: "\u25BC"; enabled: index < bootDeviceModel.count - 1; flat: true
                        onClicked: bootDeviceModel.move(index, index + 1, 1)
                    }
                }
            }
        }
    }

    // --- Firmware editor ---
    Dialog {
        id: firmwareDialog
        title: "Change Firmware"
        modal: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 360)
        standardButtons: Dialog.Ok | Dialog.Cancel
        onOpened: fwCombo.currentIndex = VmDetails.firmware === "UEFI" ? 1 : 0
        onAccepted: VmDetails.applyFirmware(AppController.currentUri, fwCombo.currentValue)
        ColumnLayout {
            anchors.fill: parent
            Label { text: "Firmware type:" }
            ComboBox {
                id: fwCombo
                Layout.fillWidth: true
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "BIOS", value: "bios" },
                    { text: "UEFI", value: "efi" }
                ]
            }
        }
    }

    // --- Graphics editor ---
    Dialog {
        id: graphicsDialog
        title: "Change Graphics"
        modal: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 360)
        standardButtons: Dialog.Ok | Dialog.Cancel
        onOpened: gfxCombo.currentIndex = ["SPICE", "VNC", "None"].indexOf(VmDetails.graphicsType) >= 0 ? ["SPICE", "VNC", "None"].indexOf(VmDetails.graphicsType) : 2
        onAccepted: VmDetails.setGraphics(AppController.currentUri, gfxCombo.currentValue)
        ColumnLayout {
            anchors.fill: parent
            Label { text: "Graphics type:" }
            ComboBox {
                id: gfxCombo
                Layout.fillWidth: true
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "SPICE", value: "spice" },
                    { text: "VNC", value: "vnc" },
                    { text: "None", value: "none" }
                ]
            }
        }
    }

    // --- Video editor ---
    Dialog {
        id: videoDialog
        title: "Change Video"
        modal: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 360)
        standardButtons: Dialog.Ok | Dialog.Cancel
        onOpened: {
            const models = ["Virtio","QXL","VGA","Bochs","Ramfb","None"];
            vidCombo.currentIndex = Math.max(0, models.indexOf(VmDetails.videoModel));
        }
        onAccepted: VmDetails.setVideo(AppController.currentUri, vidCombo.currentValue, vid3d.checked)
        ColumnLayout {
            anchors.fill: parent
            Label { text: "Video model:" }
            ComboBox {
                id: vidCombo
                Layout.fillWidth: true
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "Virtio", value: "virtio" },
                    { text: "QXL", value: "qxl" },
                    { text: "VGA", value: "vga" },
                    { text: "Bochs", value: "bochs" },
                    { text: "Ramfb", value: "ramfb" },
                    { text: "None", value: "none" }
                ]
            }
            CheckBox { id: vid3d; text: "3D acceleration"; checked: VmDetails.videoDetails.indexOf("3D") >= 0 }
        }
    }

    // --- Sound editor ---
    Dialog {
        id: soundDialog
        title: "Change Sound"
        modal: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 360)
        standardButtons: Dialog.Ok | Dialog.Cancel
        onOpened: {
            const models = ["ICH9","ICH6","AC97","USB","None"];
            sndCombo.currentIndex = Math.max(0, models.indexOf(VmDetails.soundModel));
        }
        onAccepted: VmDetails.setSound(AppController.currentUri, sndCombo.currentValue)
        ColumnLayout {
            anchors.fill: parent
            Label { text: "Sound device:" }
            ComboBox {
                id: sndCombo
                Layout.fillWidth: true
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "ICH9", value: "ich9" },
                    { text: "ICH6", value: "ich6" },
                    { text: "AC97", value: "ac97" },
                    { text: "USB", value: "usb" },
                    { text: "None", value: "none" }
                ]
            }
        }
    }

    // --- TPM editor ---
    Dialog {
        id: tpmDialog
        title: "Change TPM"
        modal: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 360)
        standardButtons: Dialog.Ok | Dialog.Cancel
        onOpened: {
            const models = ["CRB","TIS","None"];
            tpmCombo.currentIndex = Math.max(0, models.indexOf(VmDetails.tpmModel));
        }
        onAccepted: VmDetails.setTpm(AppController.currentUri, tpmCombo.currentValue)
        ColumnLayout {
            anchors.fill: parent
            Label { text: "TPM model:" }
            ComboBox {
                id: tpmCombo
                Layout.fillWidth: true
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "CRB (recommended)", value: "tpm-crb" },
                    { text: "TIS", value: "tpm-tis" },
                    { text: "None (remove)", value: "none" }
                ]
            }
        }
    }

    // --- Watchdog editor ---
    Dialog {
        id: watchdogDialog
        title: "Change Watchdog"
        modal: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 360)
        standardButtons: Dialog.Ok | Dialog.Cancel
        onAccepted: VmDetails.setWatchdog(AppController.currentUri, wdModelCombo.currentValue, wdActionCombo.currentValue)
        ColumnLayout {
            anchors.fill: parent
            Label { text: "Model:" }
            ComboBox {
                id: wdModelCombo
                Layout.fillWidth: true
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "i6300esb", value: "i6300esb" },
                    { text: "ib700", value: "ib700" },
                    { text: "diag288", value: "diag288" },
                    { text: "None (remove)", value: "none" }
                ]
            }
            Label { text: "Action on timeout:" }
            ComboBox {
                id: wdActionCombo
                Layout.fillWidth: true
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "Reset", value: "reset" },
                    { text: "Shutdown", value: "shutdown" },
                    { text: "Power Off", value: "poweroff" },
                    { text: "Pause", value: "pause" },
                    { text: "None", value: "none" }
                ]
            }
        }
    }

    // --- RNG editor ---
    Dialog {
        id: rngDialog
        title: "Change RNG"
        modal: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 360)
        standardButtons: Dialog.Ok | Dialog.Cancel
        onAccepted: VmDetails.setRng(AppController.currentUri, rngCombo.currentValue)
        ColumnLayout {
            anchors.fill: parent
            Label { text: "Random number source:" }
            ComboBox {
                id: rngCombo
                Layout.fillWidth: true
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "/dev/urandom (recommended)", value: "/dev/urandom" },
                    { text: "/dev/random", value: "/dev/random" },
                    { text: "None (remove)", value: "none" }
                ]
            }
        }
    }

    // --- Memballoon editor ---
    Dialog {
        id: memballoonDialog
        title: "Change Memory Balloon"
        modal: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 360)
        standardButtons: Dialog.Ok | Dialog.Cancel
        onAccepted: VmDetails.applyMemballoon(AppController.currentUri, mbCombo.currentValue)
        ColumnLayout {
            anchors.fill: parent
            Label { text: "Memory balloon model:" }
            ComboBox {
                id: mbCombo
                Layout.fillWidth: true
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "VirtIO", value: "virtio" },
                    { text: "None (disabled)", value: "none" }
                ]
            }
        }
    }

    // --- Add filesystem dialog ---
    Dialog {
        id: addFsDialog
        title: "Add Shared Folder"
        modal: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 480)
        standardButtons: Dialog.Ok | Dialog.Cancel
        onAccepted: VmDetails.addFilesystem(AppController.currentUri, fsDriverCombo.currentValue, fsSourceField.text, fsTargetField.text)
        ColumnLayout {
            anchors.fill: parent
            spacing: 8
            Label { text: "Driver:" }
            ComboBox {
                id: fsDriverCombo
                Layout.fillWidth: true
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "virtiofs", value: "virtiofs" },
                    { text: "9p", value: "9p" }
                ]
            }
            Label { text: "Host source directory:" }
            TextField { id: fsSourceField; Layout.fillWidth: true; placeholderText: "/path/on/host" }
            Label { text: "Guest mount tag:" }
            TextField { id: fsTargetField; Layout.fillWidth: true; placeholderText: "shared" }
        }
    }

    // --- Add channel dialog ---
    Dialog {
        id: addChannelDialog
        title: "Add Channel"
        modal: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 420)
        standardButtons: Dialog.Ok | Dialog.Cancel
        onAccepted: VmDetails.addChannel(AppController.currentUri, chTypeCombo.currentValue, chTargetCombo.currentValue)
        ColumnLayout {
            anchors.fill: parent
            spacing: 8
            Label { text: "Channel type:" }
            ComboBox {
                id: chTypeCombo
                Layout.fillWidth: true
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "spicevmc", value: "spicevmc" },
                    { text: "unix", value: "unix" }
                ]
            }
            Label { text: "Target:" }
            ComboBox {
                id: chTargetCombo
                Layout.fillWidth: true
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "SPICE Agent", value: "com.redhat.spice.0" },
                    { text: "QEMU Guest Agent", value: "org.qemu.guest_agent.0" }
                ]
            }
        }
    }

    // --- Add input device dialog ---
    Dialog {
        id: addInputDialog
        title: "Add Input Device"
        modal: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 360)
        standardButtons: Dialog.Ok | Dialog.Cancel
        onAccepted: VmDetails.addInput(AppController.currentUri, inputTypeCombo.currentValue, inputBusCombo.currentValue)
        ColumnLayout {
            anchors.fill: parent
            spacing: 8
            Label { text: "Type:" }
            ComboBox {
                id: inputTypeCombo
                Layout.fillWidth: true
                model: ["tablet", "mouse", "keyboard"]
            }
            Label { text: "Bus:" }
            ComboBox {
                id: inputBusCombo
                Layout.fillWidth: true
                model: ["usb", "virtio", "ps2"]
            }
        }
    }

    // --- Add controller dialog ---
    Dialog {
        id: addControllerDialog
        title: "Add Controller"
        modal: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 420)
        standardButtons: Dialog.Ok | Dialog.Cancel
        onAccepted: VmDetails.addController(AppController.currentUri, ctrlTypeCombo.currentValue, ctrlModelField.text)
        ColumnLayout {
            anchors.fill: parent
            spacing: 8
            Label { text: "Type:" }
            ComboBox {
                id: ctrlTypeCombo
                Layout.fillWidth: true
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "USB", value: "usb" },
                    { text: "SCSI", value: "scsi" },
                    { text: "VirtIO Serial", value: "virtio-serial" }
                ]
            }
            Label { text: "Model (optional):" }
            TextField { id: ctrlModelField; Layout.fillWidth: true; placeholderText: "e.g. qemu-xhci" }
        }
    }

    // --- CD-ROM file picker ---
    FileDialog {
        id: cdromFilePicker
        property string targetDev: ""
        title: "Select ISO image"
        nameFilters: ["ISO images (*.iso)", "All files (*)"]
        onAccepted: {
            const path = selectedFile.toString().replace(/^file:\/\//, "");
            VmDetails.changeCdromMedia(AppController.currentUri, targetDev, path);
        }
    }

    // --- CPU Pinning editor ---
    Dialog {
        id: cpuPinDialog
        title: "Edit CPU Pinning"
        modal: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 60, 480)
        standardButtons: Dialog.Ok | Dialog.Cancel
        onOpened: {
            let lines = [];
            for (let i = 0; i < VmDetails.pinVcpus.length; ++i)
                lines.push(VmDetails.pinVcpus[i] + ":" + VmDetails.pinCpusets[i]);
            pinField.text = lines.join("\n");
            emuPinField.text = VmDetails.emulatorpin;
        }
        onAccepted: {
            const pairs = pinField.text.trim().split("\n").filter(s => s.length > 0).join(";");
            VmDetails.setCpuPinning(AppController.currentUri, pairs, emuPinField.text.trim());
        }
        ColumnLayout {
            anchors.fill: parent
            spacing: 8
            Label { text: "vCPU pinning (one per line, format: vcpu:cpuset):" }
            TextArea {
                id: pinField
                Layout.fillWidth: true
                Layout.preferredHeight: 120
                placeholderText: "0:0-1\n1:2-3"
                font.family: "monospace"
            }
            Label { text: "Emulator thread pinning (cpuset):" }
            TextField {
                id: emuPinField
                Layout.fillWidth: true
                placeholderText: "0-3"
            }
            Label { text: "Leave empty to remove all pinning."; opacity: 0.62 }
        }
    }

    header: Kirigami.InlineMessage {
        visible: VmDetails.lastError.length > 0
        type: Kirigami.MessageType.Error
        text: VmDetails.lastError
        position: Kirigami.InlineMessage.Position.Header
        Layout.fillWidth: true
    }

    ColumnLayout {
        width: parent.width
        spacing: Kirigami.Units.largeSpacing

        Rectangle {
            Layout.fillWidth: true
            radius: Kirigami.Units.largeSpacing
            color: Qt.rgba(
                Kirigami.Theme.highlightColor.r,
                Kirigami.Theme.highlightColor.g,
                Kirigami.Theme.highlightColor.b,
                0.08
            )
            border.width: 1
            border.color: Qt.rgba(
                Kirigami.Theme.highlightColor.r,
                Kirigami.Theme.highlightColor.g,
                Kirigami.Theme.highlightColor.b,
                0.22
            )

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.largeSpacing

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.largeSpacing

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing

                            Kirigami.Heading {
                                level: 1
                                text: VmDetails.name
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }

                            StatusBadge {
                                text: vmState.length > 0 ? vmState : "Unknown"
                                tone: root.stateTone(vmState)
                            }
                        }

                        Label {
                            text: VmDetails.osType + " guest on " + VmDetails.arch + " with " + VmDetails.firmware + " firmware"
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            opacity: 0.78
                        }

                        Label {
                            text: VmDetails.uuid
                            font.family: "monospace"
                            opacity: 0.58
                            Layout.fillWidth: true
                            elide: Text.ElideMiddle
                        }
                    }

                    Flow {
                        Layout.alignment: Qt.AlignTop
                        spacing: Kirigami.Units.smallSpacing

                        Button {
                            text: "Start"
                            icon.name: "media-playback-start"
                            enabled: isShutoff
                            onClicked: AppController.startVm(VmDetails.uuid)
                        }

                        Button {
                            text: (isPaused || isSuspended) ? "Resume" : "Pause"
                            icon.name: (isPaused || isSuspended) ? "media-playback-start" : "media-playback-pause"
                            enabled: isRunning || isPaused || isSuspended
                            onClicked: {
                                if (isSuspended) {
                                    AppController.wakeVm(VmDetails.uuid);
                                } else if (isPaused) {
                                    AppController.resumeVm(VmDetails.uuid);
                                } else {
                                    AppController.pauseVm(VmDetails.uuid);
                                }
                            }
                        }

                        Button {
                            text: "Shutdown"
                            icon.name: "system-shutdown"
                            enabled: isRunning
                            onClicked: AppController.shutdownVm(VmDetails.uuid)
                        }

                        Button {
                            text: "Console"
                            icon.name: "video-display"
                            enabled: isRunning
                            onClicked: AppController.launchConsole(VmDetails.uuid)
                        }

                        Button {
                            text: "Force off"
                            icon.name: "process-stop"
                            enabled: isRunning || isPaused || isSuspended
                            onClicked: AppController.forceStopVm(VmDetails.uuid)
                        }
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.largeSpacing

                    MetricTile {
                        title: "vCPUs"
                        value: VmDetails.vcpus.toString()
                        detail: VmDetails.cpuMode + (VmDetails.cpuModel.length > 0 ? " / " + VmDetails.cpuModel : "")
                        iconName: "cpu"
                    }

                    MetricTile {
                        title: "Memory"
                        value: (VmDetails.memoryKib / 1024).toFixed(0) + " MiB"
                        detail: "Assigned guest RAM"
                        iconName: "memory"
                    }

                    MetricTile {
                        title: "Disks"
                        value: VmDetails.diskTargets.length.toString()
                        detail: VmDetails.diskTargets.length > 0 ? VmDetails.diskTargets.join(" | ") : "No storage attached"
                        iconName: "drive-harddisk"
                    }

                    MetricTile {
                        title: "NICs"
                        value: VmDetails.netMacs.length.toString()
                        detail: VmDetails.netSources.length > 0 ? VmDetails.netSources.join(" | ") : "No network interfaces"
                        iconName: "network-wired"
                    }
                }
            }
        }

        SectionPanel {
            Layout.fillWidth: true
            title: "Hardware profile"
            subtitle: "Configuration details relevant when tuning, cloning, or moving this guest."
            iconName: "settings-configure"
            headerActions: [
                {
                    text: "Configure",
                    iconName: "configure",
                    onTriggered: function() { vmConfigDialog.open(); }
                },
                {
                    text: "Firmware",
                    iconName: "preferences-system",
                    onTriggered: function() { firmwareDialog.open(); }
                }
            ]

            content: [
                GridLayout {
                    columns: width > Kirigami.Units.gridUnit * 40 ? 2 : 1
                    columnSpacing: Kirigami.Units.largeSpacing
                    rowSpacing: Kirigami.Units.smallSpacing
                    Layout.fillWidth: true

                    Label { text: "Operating System"; opacity: 0.62 }
                    Label { text: VmDetails.osName.length > 0 ? VmDetails.osName : (VmDetails.osType + " / " + VmDetails.arch) }

                    Label { text: "Firmware"; opacity: 0.62 }
                    Label { text: VmDetails.firmware }

                    Label { text: "OS type"; opacity: 0.62 }
                    Label { text: VmDetails.osType + " / " + VmDetails.arch }

                    Label { text: "CPU mode"; opacity: 0.62 }
                    Label { text: VmDetails.cpuMode + (VmDetails.cpuModel.length > 0 ? " (" + VmDetails.cpuModel + ")" : "") }

                    Label { text: "vCPUs"; opacity: 0.62 }
                    Label { text: VmDetails.vcpus }

                    Label { text: "Memory"; opacity: 0.62 }
                    Label { text: (VmDetails.memoryKib / 1024).toFixed(0) + " MiB" }
                }
            ]
        }

        SectionPanel {
            Layout.fillWidth: true
            title: "Boot order"
            subtitle: "Device boot priority sequence."
            iconName: "system-run"
            headerActions: [
                {
                    text: "Edit",
                    iconName: "document-edit",
                    onTriggered: function() { bootOrderDialog.open(); }
                }
            ]

            content: [
                Repeater {
                    model: VmDetails.bootOrder.length

                    delegate: Label {
                        required property int index
                        Layout.fillWidth: true
                        text: (index + 1) + ". " + VmDetails.bootOrder[index]
                    }
                },

                Label {
                    visible: VmDetails.bootOrder.length === 0
                    text: "No boot order defined"
                    opacity: 0.62
                }
            ]
        }

        SectionPanel {
            Layout.fillWidth: true
            title: "Display & media"
            subtitle: "Graphics adapter, video model, and sound device."
            iconName: "video-display"
            headerActions: [
                {
                    text: "Graphics",
                    iconName: "preferences-desktop-display",
                    onTriggered: function() { graphicsDialog.open(); }
                },
                {
                    text: "Video",
                    iconName: "video-display",
                    onTriggered: function() { videoDialog.open(); }
                },
                {
                    text: "Sound",
                    iconName: "audio-card",
                    onTriggered: function() { soundDialog.open(); }
                }
            ]

            content: [
                GridLayout {
                    columns: width > Kirigami.Units.gridUnit * 40 ? 2 : 1
                    columnSpacing: Kirigami.Units.largeSpacing
                    rowSpacing: Kirigami.Units.smallSpacing
                    Layout.fillWidth: true

                    Label { text: "Graphics"; opacity: 0.62 }
                    Label {
                        text: {
                            if (VmDetails.graphicsType.length === 0) return "None";
                            let s = VmDetails.graphicsType;
                            if (VmDetails.graphicsPort.length > 0)
                                s += " (port " + VmDetails.graphicsPort + ")";
                            if (VmDetails.graphicsListen.length > 0)
                                s += " on " + VmDetails.graphicsListen;
                            return s;
                        }
                    }

                    Label { text: "Video"; opacity: 0.62 }
                    Label {
                        text: {
                            if (VmDetails.videoModel.length === 0) return "None";
                            let s = VmDetails.videoModel;
                            if (VmDetails.videoDetails.length > 0)
                                s += " (" + VmDetails.videoDetails + ")";
                            return s;
                        }
                    }

                    Label { text: "Sound"; opacity: 0.62 }
                    Label { text: VmDetails.soundModel.length > 0 ? VmDetails.soundModel : "None" }
                }
            ]
        }

        SectionPanel {
            Layout.fillWidth: true
            title: "TPM"
            subtitle: "Trusted Platform Module configuration."
            iconName: "security-high"
            headerActions: [
                {
                    text: "Edit",
                    iconName: "document-edit",
                    onTriggered: function() { tpmDialog.open(); }
                }
            ]

            content: [
                GridLayout {
                    visible: VmDetails.tpmModel.length > 0
                    columns: width > Kirigami.Units.gridUnit * 40 ? 2 : 1
                    columnSpacing: Kirigami.Units.largeSpacing
                    rowSpacing: Kirigami.Units.smallSpacing
                    Layout.fillWidth: true

                    Label { text: "Model"; opacity: 0.62 }
                    Label { text: VmDetails.tpmModel }

                    Label { text: "Version"; opacity: 0.62 }
                    Label { text: VmDetails.tpmVersion }
                },

                Label {
                    visible: VmDetails.tpmModel.length === 0
                    text: "No TPM configured"
                    opacity: 0.62
                }
            ]
        }

        SectionPanel {
            Layout.fillWidth: true
            title: "Storage devices"
            subtitle: "Attached guest disks and their backing sources."
            iconName: "drive-harddisk"
            headerActions: [
                {
                    text: "Add disk",
                    iconName: "list-add",
                    onTriggered: function() { addDiskDialog.open(); }
                }
            ]

            content: [
                Repeater {
                    model: VmDetails.diskTargets.length

                    delegate: Rectangle {
                        required property int index
                        readonly property string diskTarget: VmDetails.diskTargets[index]
                        Layout.fillWidth: true
                        implicitHeight: diskContent.implicitHeight + Kirigami.Units.largeSpacing * 2
                        radius: Kirigami.Units.largeSpacing
                        color: Qt.rgba(
                            Kirigami.Theme.backgroundColor.r,
                            Kirigami.Theme.backgroundColor.g,
                            Kirigami.Theme.backgroundColor.b,
                            0.7
                        )
                        border.width: 1
                        border.color: Qt.rgba(
                            Kirigami.Theme.textColor.r,
                            Kirigami.Theme.textColor.g,
                            Kirigami.Theme.textColor.b,
                            0.08
                        )

                        ColumnLayout {
                            id: diskContent
                            anchors.fill: parent
                            anchors.margins: Kirigami.Units.largeSpacing
                            spacing: Kirigami.Units.smallSpacing

                            RowLayout {
                                Layout.fillWidth: true

                                Kirigami.Heading {
                                    level: 4
                                    text: diskTarget
                                }

                                StatusBadge {
                                    text: VmDetails.diskBuses[index] + " / " + VmDetails.diskTypes[index]
                                    compact: true
                                }

                                Item { Layout.fillWidth: true }

                                Button {
                                    visible: VmDetails.diskTypes[index] === "cdrom"
                                    text: VmDetails.diskSources[index].length > 0 ? "Change ISO" : "Insert ISO"
                                    icon.name: "media-optical"
                                    onClicked: {
                                        cdromFilePicker.targetDev = diskTarget;
                                        cdromFilePicker.open();
                                    }
                                }

                                Button {
                                    visible: VmDetails.diskTypes[index] === "cdrom" && VmDetails.diskSources[index].length > 0
                                    text: "Eject"
                                    icon.name: "media-eject"
                                    onClicked: VmDetails.ejectCdrom(AppController.currentUri, diskTarget)
                                }

                                Button {
                                    text: "Remove"
                                    icon.name: "edit-delete"
                                    onClicked: {
                                        removeDiskDialog.target = diskTarget;
                                        removeDiskDialog.open();
                                    }
                                }
                            }

                            Label {
                                text: VmDetails.diskSources[index].length > 0 ? VmDetails.diskSources[index] : "(no source)"
                                Layout.fillWidth: true
                                elide: Text.ElideMiddle
                                font.family: "monospace"
                                opacity: 0.72
                            }
                        }
                    }
                },

                Label {
                    visible: VmDetails.diskTargets.length === 0
                    text: "No disks attached"
                    opacity: 0.62
                }
            ]
        }

        SectionPanel {
            Layout.fillWidth: true
            title: "Network interfaces"
            subtitle: "NIC models, attachment source, and lifecycle actions."
            iconName: "network-wired"
            headerActions: [
                {
                    text: "Add NIC",
                    iconName: "list-add",
                    onTriggered: function() { addNetworkDialog.open(); }
                },
                {
                    text: "Host device",
                    iconName: "computer",
                    onTriggered: function() { addHostDeviceDialog.open(); }
                }
            ]

            content: [
                Repeater {
                    model: VmDetails.netMacs.length

                    delegate: Rectangle {
                        required property int index
                        readonly property string nicMac: VmDetails.netMacs[index]
                        Layout.fillWidth: true
                        implicitHeight: nicContent.implicitHeight + Kirigami.Units.largeSpacing * 2
                        radius: Kirigami.Units.largeSpacing
                        color: Qt.rgba(
                            Kirigami.Theme.backgroundColor.r,
                            Kirigami.Theme.backgroundColor.g,
                            Kirigami.Theme.backgroundColor.b,
                            0.7
                        )
                        border.width: 1
                        border.color: Qt.rgba(
                            Kirigami.Theme.textColor.r,
                            Kirigami.Theme.textColor.g,
                            Kirigami.Theme.textColor.b,
                            0.08
                        )

                        ColumnLayout {
                            id: nicContent
                            anchors.fill: parent
                            anchors.margins: Kirigami.Units.largeSpacing
                            spacing: Kirigami.Units.smallSpacing

                            RowLayout {
                                Layout.fillWidth: true

                                Kirigami.Heading {
                                    level: 4
                                    text: nicMac.length > 0 ? nicMac : "(no MAC)"
                                    font.family: "monospace"
                                }

                                StatusBadge {
                                    text: VmDetails.netTypes[index] + (VmDetails.netModels[index].length > 0 ? " / " + VmDetails.netModels[index] : "")
                                    compact: true
                                }

                                Item { Layout.fillWidth: true }

                                Button {
                                    text: "Change source"
                                    icon.name: "network-wired"
                                    enabled: nicMac.length > 0
                                    onClicked: {
                                        changeNicSourceDialog.mac = nicMac;
                                        changeNicSourceDialog.open();
                                    }
                                }

                                Button {
                                    text: "Remove"
                                    icon.name: "edit-delete"
                                    enabled: nicMac.length > 0
                                    onClicked: {
                                        removeNicDialog.mac = nicMac;
                                        removeNicDialog.open();
                                    }
                                }
                            }

                            Label {
                                text: VmDetails.netSources[index]
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                opacity: 0.72
                            }
                        }
                    }
                },

                Label {
                    visible: VmDetails.netMacs.length === 0
                    text: "No network interfaces attached"
                    opacity: 0.62
                }
            ]
        }

        SectionPanel {
            Layout.fillWidth: true
            title: "Host devices"
            subtitle: "PCI and USB devices passed through from the host."
            iconName: "drive-removable-media"
            headerActions: [
                {
                    text: "Add device",
                    iconName: "list-add",
                    onTriggered: function() { addHostDeviceDialog.open(); }
                }
            ]

            content: [
                Repeater {
                    model: VmDetails.hostdevNames.length

                    delegate: RowLayout {
                        required property int index
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        Label {
                            text: VmDetails.hostdevNames[index]
                            Layout.fillWidth: true
                        }

                        StatusBadge {
                            text: VmDetails.hostdevTypes[index]
                            compact: true
                        }
                    }
                },

                Label {
                    visible: VmDetails.hostdevNames.length === 0
                    text: "No host devices attached"
                    opacity: 0.62
                }
            ]
        }

        SectionPanel {
            Layout.fillWidth: true
            title: "Shared folders"
            subtitle: "Filesystem passthrough between host and guest."
            iconName: "folder-remote"
            headerActions: [
                {
                    text: "Add folder",
                    iconName: "list-add",
                    onTriggered: function() { addFsDialog.open(); }
                }
            ]

            content: [
                Repeater {
                    model: VmDetails.fsSources.length

                    delegate: RowLayout {
                        required property int index
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.largeSpacing

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing

                            Label {
                                text: VmDetails.fsTargets[index]
                                font.bold: true
                            }

                            Label {
                                text: VmDetails.fsSources[index]
                                font.family: "monospace"
                                opacity: 0.72
                                Layout.fillWidth: true
                                elide: Text.ElideMiddle
                            }
                        }

                        StatusBadge {
                            text: VmDetails.fsDrivers[index]
                            compact: true
                        }

                        Button {
                            text: "Remove"
                            icon.name: "edit-delete"
                            onClicked: VmDetails.removeFilesystem(AppController.currentUri, VmDetails.fsTargets[index])
                        }
                    }
                },

                Label {
                    visible: VmDetails.fsSources.length === 0
                    text: "No shared folders configured"
                    opacity: 0.62
                }
            ]
        }

        SectionPanel {
            Layout.fillWidth: true
            title: "CPU pinning"
            subtitle: "vCPU-to-physical-core affinity assignments."
            iconName: "cpu"
            headerActions: [
                {
                    text: "Edit",
                    iconName: "document-edit",
                    onTriggered: function() { cpuPinDialog.open(); }
                }
            ]

            content: [
                Repeater {
                    model: VmDetails.pinVcpus.length

                    delegate: Label {
                        required property int index
                        Layout.fillWidth: true
                        text: "vCPU " + VmDetails.pinVcpus[index] + " → cores " + VmDetails.pinCpusets[index]
                    }
                },

                Label {
                    visible: VmDetails.emulatorpin.length > 0
                    text: "Emulator thread → cores " + VmDetails.emulatorpin
                },

                Label {
                    visible: VmDetails.pinVcpus.length === 0 && VmDetails.emulatorpin.length === 0
                    text: "No CPU pinning configured"
                    opacity: 0.62
                }
            ]
        }

        SectionPanel {
            Layout.fillWidth: true
            title: "Serial & console ports"
            subtitle: "Character device endpoints."
            iconName: "utilities-terminal"

            content: [
                Repeater {
                    model: VmDetails.serialNames.length

                    delegate: RowLayout {
                        required property int index
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        Label {
                            text: VmDetails.serialNames[index]
                            Layout.fillWidth: true
                        }

                        Label {
                            text: VmDetails.serialDetails[index]
                            opacity: 0.62
                        }
                    }
                },

                Label {
                    visible: VmDetails.serialNames.length === 0
                    text: "No serial ports configured"
                    opacity: 0.62
                }
            ]
        }

        SectionPanel {
            Layout.fillWidth: true
            title: "Channels"
            subtitle: "Guest communication channels (SPICE agent, guest agent, etc.)."
            iconName: "network-connect"
            headerActions: [
                {
                    text: "Add channel",
                    iconName: "list-add",
                    onTriggered: function() { addChannelDialog.open(); }
                }
            ]

            content: [
                Repeater {
                    model: VmDetails.channelNames.length

                    delegate: RowLayout {
                        required property int index
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        Label {
                            text: VmDetails.channelNames[index]
                            Layout.fillWidth: true
                        }

                        Label {
                            text: VmDetails.channelDetails[index]
                            opacity: 0.62
                        }

                        // Derive target_name from channelNames for removal.
                        // channelNames shows display names; channelDetails has the raw info.
                        // We need the target_name which we can recover from the display name.
                        Button {
                            text: "Remove"
                            icon.name: "edit-delete"
                            flat: true
                            onClicked: {
                                // Map display names back to target names
                                const name = VmDetails.channelNames[index];
                                let target = name;
                                if (name === "SPICE Agent") target = "com.redhat.spice.0";
                                else if (name === "QEMU Guest Agent") target = "org.qemu.guest_agent.0";
                                VmDetails.removeChannel(AppController.currentUri, target);
                            }
                        }
                    }
                },

                Label {
                    visible: VmDetails.channelNames.length === 0
                    text: "No channels configured"
                    opacity: 0.62
                }
            ]
        }

        SectionPanel {
            Layout.fillWidth: true
            title: "Input devices"
            subtitle: "Keyboard, mouse, and tablet emulation."
            iconName: "input-keyboard"
            headerActions: [
                {
                    text: "Add input",
                    iconName: "list-add",
                    onTriggered: function() { addInputDialog.open(); }
                }
            ]

            content: [
                Repeater {
                    model: VmDetails.inputNames.length

                    delegate: Label {
                        required property int index
                        Layout.fillWidth: true
                        text: VmDetails.inputNames[index]
                    }
                },

                Label {
                    visible: VmDetails.inputNames.length === 0
                    text: "No input devices configured"
                    opacity: 0.62
                }
            ]
        }

        SectionPanel {
            Layout.fillWidth: true
            title: "Controllers"
            subtitle: "USB, SCSI, VirtIO-serial, and PCI controllers."
            iconName: "drive-harddisk"
            headerActions: [
                {
                    text: "Add controller",
                    iconName: "list-add",
                    onTriggered: function() { addControllerDialog.open(); }
                }
            ]

            content: [
                Repeater {
                    model: VmDetails.controllerNames.length

                    delegate: Label {
                        required property int index
                        Layout.fillWidth: true
                        text: VmDetails.controllerNames[index]
                    }
                },

                Label {
                    visible: VmDetails.controllerNames.length === 0
                    text: "No controllers"
                    opacity: 0.62
                }
            ]
        }

        SectionPanel {
            Layout.fillWidth: true
            title: "Miscellaneous devices"
            subtitle: "RNG, watchdog, memory balloon, and other virtual hardware."
            iconName: "preferences-system"
            headerActions: [
                {
                    text: "RNG",
                    iconName: "roll",
                    onTriggered: function() { rngDialog.open(); }
                },
                {
                    text: "Watchdog",
                    iconName: "chronometer",
                    onTriggered: function() { watchdogDialog.open(); }
                },
                {
                    text: "Balloon",
                    iconName: "memory",
                    onTriggered: function() { memballoonDialog.open(); }
                }
            ]

            content: [
                GridLayout {
                    columns: width > Kirigami.Units.gridUnit * 40 ? 2 : 1
                    columnSpacing: Kirigami.Units.largeSpacing
                    rowSpacing: Kirigami.Units.smallSpacing
                    Layout.fillWidth: true

                    Label { text: "RNG"; opacity: 0.62 }
                    Label { text: VmDetails.rngBackend.length > 0 ? VmDetails.rngBackend : "None" }

                    Label { text: "Watchdog"; opacity: 0.62 }
                    Label { text: VmDetails.watchdogModel.length > 0 ? VmDetails.watchdogModel + " (" + VmDetails.watchdogAction + ")" : "None" }

                    Label { text: "Memory balloon"; opacity: 0.62 }
                    Label { text: VmDetails.memballoon.length > 0 ? VmDetails.memballoon : "None" }
                }
            ]
        }
    }

    Kirigami.PromptDialog {
        id: removeDiskDialog
        property string target: ""
        title: "Remove disk"
        subtitle: "Detach disk \"" + target + "\" from this VM? The backing image file is left on disk."
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: VmDetails.removeDisk(AppController.currentUri, target)
    }

    Kirigami.PromptDialog {
        id: removeNicDialog
        property string mac: ""
        title: "Remove NIC"
        subtitle: "Detach NIC \"" + mac + "\" from this VM?"
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: VmDetails.removeNetwork(AppController.currentUri, mac)
    }
}
