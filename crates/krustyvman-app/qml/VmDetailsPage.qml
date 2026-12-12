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

    // Entry points used when the console viewer hands over "Clone…" /
    // "Delete…" (see Main.qml handleActivation).
    function openCloneDialog() { cloneVmDialog.open(); }
    function openDeleteDialog() { deleteVmDialog.open(); }

    actions: [
        Kirigami.Action {
            text: "Power On"
            icon.name: "system-shutdown"
            visible: root.isShutoff || root.vmState.length === 0
            enabled: root.isShutoff
            onTriggered: AppController.startVm(VmDetails.uuid)
        },
        Kirigami.Action {
            text: (root.isPaused || root.isSuspended) ? "Resume" : "Pause"
            icon.name: (root.isPaused || root.isSuspended) ? "media-playback-start" : "media-playback-pause"
            visible: !root.isShutoff && root.vmState.length > 0
            enabled: root.isRunning || root.isPaused || root.isSuspended
            onTriggered: {
                if (root.isSuspended) {
                    AppController.wakeVm(VmDetails.uuid);
                } else if (root.isPaused) {
                    AppController.resumeVm(VmDetails.uuid);
                } else {
                    AppController.pauseVm(VmDetails.uuid);
                }
            }
        },
        Kirigami.Action {
            text: "Shut Down"
            icon.name: "media-playback-stop"
            visible: !root.isShutoff && root.vmState.length > 0
            enabled: root.isRunning
            onTriggered: AppController.shutdownVm(VmDetails.uuid)
        },
        Kirigami.Action {
            text: "Force Off"
            icon.name: "process-stop"
            displayHint: Kirigami.DisplayHint.AlwaysHide
            enabled: root.isRunning || root.isPaused || root.isSuspended
            onTriggered: AppController.forceStopVm(VmDetails.uuid)
        },
        Kirigami.Action {
            text: "Console"
            icon.name: "video-display"
            enabled: root.isRunning
            onTriggered: AppController.launchConsole(VmDetails.uuid)
        },
        Kirigami.Action {
            text: "Snapshots"
            icon.name: "view-list-details"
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
            text: "Configure…"
            icon.name: "configure"
            enabled: VmDetails.uuid.length > 0
            onTriggered: vmConfigDialog.open()
        },
        Kirigami.Action {
            text: "Reload"
            icon.name: "view-refresh"
            displayHint: Kirigami.DisplayHint.AlwaysHide
            onTriggered: VmDetails.loadFromUuid(AppController.currentUri, VmDetails.uuid)
        },
        Kirigami.Action {
            text: "Edit XML"
            icon.name: "text-xml"
            displayHint: Kirigami.DisplayHint.AlwaysHide
            enabled: VmDetails.uuid.length > 0
            onTriggered: {
                VmDetails.loadXml(AppController.currentUri, VmDetails.uuid);
                applicationWindow().pageStack.push("qrc:/qt/qml/io/github/krustyvman/Krustyvman/qml/VmXmlEditorPage.qml");
            }
        },
        Kirigami.Action {
            text: "Back Up…"
            icon.name: "document-save-as"
            displayHint: Kirigami.DisplayHint.AlwaysHide
            enabled: VmDetails.uuid.length > 0 && !BackupController.running
            onTriggered: backupVmDialog.open()
        },
        Kirigami.Action {
            text: "Rename…"
            icon.name: "edit-rename"
            displayHint: Kirigami.DisplayHint.AlwaysHide
            enabled: VmDetails.uuid.length > 0 && isShutoff
            onTriggered: renameVmDialog.open()
        },
        Kirigami.Action {
            text: "Clone…"
            icon.name: "edit-copy"
            displayHint: Kirigami.DisplayHint.AlwaysHide
            enabled: VmDetails.uuid.length > 0 && isShutoff
            onTriggered: cloneVmDialog.open()
        },
        Kirigami.Action {
            text: "Delete…"
            icon.name: "edit-delete"
            displayHint: Kirigami.DisplayHint.AlwaysHide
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
    Kirigami.Dialog {
        id: bootOrderDialog
        title: "Boot Order"
        preferredWidth: Kirigami.Units.gridUnit * 22
        padding: 0
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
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
            spacing: 0
            Label {
                text: "Enable boot devices and arrange them in priority order."
                color: Kirigami.Theme.disabledTextColor
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.largeSpacing
            }
            Kirigami.Separator { Layout.fillWidth: true }
            ListView {
                id: bootListView
                Layout.fillWidth: true
                Layout.preferredHeight: contentHeight
                interactive: false
                model: ListModel { id: bootDeviceModel }
                delegate: ItemDelegate {
                    width: bootListView.width
                    contentItem: RowLayout {
                        spacing: Kirigami.Units.smallSpacing
                        CheckBox {
                            checked: model.enabled
                            onToggled: bootDeviceModel.setProperty(index, "enabled", checked)
                        }
                        Kirigami.Icon {
                            source: model.key === "hd" ? "drive-harddisk"
                                : model.key === "cdrom" ? "media-optical"
                                : model.key === "network" ? "network-wired" : "media-floppy"
                            implicitWidth: Kirigami.Units.iconSizes.smallMedium
                            implicitHeight: implicitWidth
                        }
                        Label { text: model.label; Layout.fillWidth: true }
                        ToolButton {
                            icon.name: "arrow-up"
                            text: "Move Up"
                            display: AbstractButton.IconOnly
                            enabled: index > 0
                            onClicked: bootDeviceModel.move(index, index - 1, 1)
                        }
                        ToolButton {
                            icon.name: "arrow-down"
                            text: "Move Down"
                            display: AbstractButton.IconOnly
                            enabled: index < bootDeviceModel.count - 1
                            onClicked: bootDeviceModel.move(index, index + 1, 1)
                        }
                    }
                }
            }
        }
    }

    // --- Firmware editor ---
    Kirigami.Dialog {
        id: firmwareDialog
        title: "Firmware"
        preferredWidth: Kirigami.Units.gridUnit * 20
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onOpened: fwCombo.currentIndex = VmDetails.firmware === "UEFI" ? 1 : 0
        onAccepted: VmDetails.applyFirmware(AppController.currentUri, fwCombo.currentValue)
        Kirigami.FormLayout {
            ComboBox {
                id: fwCombo
                Kirigami.FormData.label: "Firmware type:"
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "BIOS", value: "bios" },
                    { text: "UEFI", value: "efi" }
                ]
            }
        }
    }

    // --- Graphics editor ---
    Kirigami.Dialog {
        id: graphicsDialog
        title: "Graphics"
        preferredWidth: Kirigami.Units.gridUnit * 20
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onOpened: gfxCombo.currentIndex = ["SPICE", "VNC", "None"].indexOf(VmDetails.graphicsType) >= 0 ? ["SPICE", "VNC", "None"].indexOf(VmDetails.graphicsType) : 2
        onAccepted: VmDetails.setGraphics(AppController.currentUri, gfxCombo.currentValue)
        Kirigami.FormLayout {
            ComboBox {
                id: gfxCombo
                Kirigami.FormData.label: "Graphics type:"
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
    Kirigami.Dialog {
        id: videoDialog
        title: "Video"
        preferredWidth: Kirigami.Units.gridUnit * 20
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onOpened: {
            const models = ["Virtio","QXL","VGA","Bochs","Ramfb","None"];
            vidCombo.currentIndex = Math.max(0, models.indexOf(VmDetails.videoModel));
        }
        onAccepted: VmDetails.setVideo(AppController.currentUri, vidCombo.currentValue, vid3d.checked)
        Kirigami.FormLayout {
            ComboBox {
                id: vidCombo
                Kirigami.FormData.label: "Video model:"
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
            CheckBox {
                id: vid3d
                text: "3D acceleration"
                checked: VmDetails.videoDetails.indexOf("3D") >= 0
            }
        }
    }

    // --- Sound editor ---
    Kirigami.Dialog {
        id: soundDialog
        title: "Sound"
        preferredWidth: Kirigami.Units.gridUnit * 20
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onOpened: {
            const models = ["ICH9","ICH6","AC97","USB","None"];
            sndCombo.currentIndex = Math.max(0, models.indexOf(VmDetails.soundModel));
        }
        onAccepted: VmDetails.setSound(AppController.currentUri, sndCombo.currentValue)
        Kirigami.FormLayout {
            ComboBox {
                id: sndCombo
                Kirigami.FormData.label: "Sound device:"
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
    Kirigami.Dialog {
        id: tpmDialog
        title: "TPM"
        preferredWidth: Kirigami.Units.gridUnit * 20
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onOpened: {
            const models = ["CRB","TIS","None"];
            tpmCombo.currentIndex = Math.max(0, models.indexOf(VmDetails.tpmModel));
        }
        onAccepted: VmDetails.setTpm(AppController.currentUri, tpmCombo.currentValue)
        Kirigami.FormLayout {
            ComboBox {
                id: tpmCombo
                Kirigami.FormData.label: "TPM model:"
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
    Kirigami.Dialog {
        id: watchdogDialog
        title: "Watchdog"
        preferredWidth: Kirigami.Units.gridUnit * 20
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: VmDetails.setWatchdog(AppController.currentUri, wdModelCombo.currentValue, wdActionCombo.currentValue)
        Kirigami.FormLayout {
            ComboBox {
                id: wdModelCombo
                Kirigami.FormData.label: "Model:"
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "i6300esb", value: "i6300esb" },
                    { text: "ib700", value: "ib700" },
                    { text: "diag288", value: "diag288" },
                    { text: "None (remove)", value: "none" }
                ]
            }
            ComboBox {
                id: wdActionCombo
                Kirigami.FormData.label: "Action on timeout:"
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
    Kirigami.Dialog {
        id: rngDialog
        title: "Random Number Generator"
        preferredWidth: Kirigami.Units.gridUnit * 22
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: VmDetails.setRng(AppController.currentUri, rngCombo.currentValue)
        Kirigami.FormLayout {
            ComboBox {
                id: rngCombo
                Kirigami.FormData.label: "Random number source:"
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
    Kirigami.Dialog {
        id: memballoonDialog
        title: "Memory Balloon"
        preferredWidth: Kirigami.Units.gridUnit * 20
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: VmDetails.applyMemballoon(AppController.currentUri, mbCombo.currentValue)
        Kirigami.FormLayout {
            ComboBox {
                id: mbCombo
                Kirigami.FormData.label: "Balloon model:"
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "VirtIO", value: "virtio" },
                    { text: "None (disabled)", value: "none" }
                ]
            }
        }
    }

    // --- Add filesystem dialog ---
    Kirigami.Dialog {
        id: addFsDialog
        title: "Add Shared Folder"
        preferredWidth: Kirigami.Units.gridUnit * 26
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: VmDetails.addFilesystem(AppController.currentUri, fsDriverCombo.currentValue, fsSourceField.text, fsTargetField.text)
        Kirigami.FormLayout {
            ComboBox {
                id: fsDriverCombo
                Kirigami.FormData.label: "Driver:"
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "virtiofs", value: "virtiofs" },
                    { text: "9p", value: "9p" }
                ]
            }
            RowLayout {
                Kirigami.FormData.label: "Host source directory:"
                TextField {
                    id: fsSourceField
                    Layout.fillWidth: true
                    Layout.minimumWidth: Kirigami.Units.gridUnit * 12
                    placeholderText: "/path/on/host"
                }
                Button {
                    icon.name: "document-open-folder"
                    text: "Browse…"
                    display: AbstractButton.IconOnly
                    onClicked: fsFolderPicker.open()
                    ToolTip.text: text
                    ToolTip.visible: hovered
                }
            }
            TextField {
                id: fsTargetField
                Kirigami.FormData.label: "Guest mount tag:"
                placeholderText: "shared"
            }
        }
        FolderDialog {
            id: fsFolderPicker
            title: "Select Shared Folder"
            onAccepted: fsSourceField.text = decodeURIComponent(selectedFolder.toString().replace(/^file:\/\//, ""))
        }
    }

    // --- Add channel dialog ---
    Kirigami.Dialog {
        id: addChannelDialog
        title: "Add Channel"
        preferredWidth: Kirigami.Units.gridUnit * 22
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: VmDetails.addChannel(AppController.currentUri, chTypeCombo.currentValue, chTargetCombo.currentValue)
        Kirigami.FormLayout {
            ComboBox {
                id: chTypeCombo
                Kirigami.FormData.label: "Channel type:"
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "spicevmc", value: "spicevmc" },
                    { text: "unix", value: "unix" }
                ]
            }
            ComboBox {
                id: chTargetCombo
                Kirigami.FormData.label: "Target:"
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "SPICE Agent", value: "com.redhat.spice.0" },
                    { text: "QEMU Guest Agent", value: "org.qemu.guest_agent.0" }
                ]
            }
        }
    }

    // --- Add input device dialog ---
    Kirigami.Dialog {
        id: addInputDialog
        title: "Add Input Device"
        preferredWidth: Kirigami.Units.gridUnit * 20
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: VmDetails.addInput(AppController.currentUri, inputTypeCombo.currentValue, inputBusCombo.currentValue)
        Kirigami.FormLayout {
            ComboBox {
                id: inputTypeCombo
                Kirigami.FormData.label: "Type:"
                model: ["tablet", "mouse", "keyboard"]
            }
            ComboBox {
                id: inputBusCombo
                Kirigami.FormData.label: "Bus:"
                model: ["usb", "virtio", "ps2"]
            }
        }
    }

    // --- Add controller dialog ---
    Kirigami.Dialog {
        id: addControllerDialog
        title: "Add Controller"
        preferredWidth: Kirigami.Units.gridUnit * 22
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
        onAccepted: VmDetails.addController(AppController.currentUri, ctrlTypeCombo.currentValue, ctrlModelField.text)
        Kirigami.FormLayout {
            ComboBox {
                id: ctrlTypeCombo
                Kirigami.FormData.label: "Type:"
                textRole: "text"; valueRole: "value"
                model: [
                    { text: "USB", value: "usb" },
                    { text: "SCSI", value: "scsi" },
                    { text: "VirtIO Serial", value: "virtio-serial" }
                ]
            }
            TextField {
                id: ctrlModelField
                Kirigami.FormData.label: "Model (optional):"
                placeholderText: "e.g. qemu-xhci"
            }
        }
    }

    // --- CD-ROM file picker ---
    FileDialog {
        id: cdromFilePicker
        property string targetDev: ""
        title: "Select ISO Image"
        nameFilters: ["ISO images (*.iso)", "All files (*)"]
        onAccepted: {
            const path = decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""));
            VmDetails.changeCdromMedia(AppController.currentUri, targetDev, path);
        }
    }

    // --- CPU Pinning editor ---
    Kirigami.Dialog {
        id: cpuPinDialog
        title: "CPU Pinning"
        preferredWidth: Kirigami.Units.gridUnit * 26
        standardButtons: Kirigami.Dialog.Ok | Kirigami.Dialog.Cancel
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
        Kirigami.FormLayout {
            TextArea {
                id: pinField
                Kirigami.FormData.label: "vCPU pinning:"
                Layout.preferredWidth: Kirigami.Units.gridUnit * 14
                Layout.preferredHeight: Kirigami.Units.gridUnit * 6
                placeholderText: "0:0-1\n1:2-3"
                font.family: "monospace"
            }
            Label {
                text: "One per line, as vcpu:cpuset."
                color: Kirigami.Theme.disabledTextColor
                font: Kirigami.Theme.smallFont
            }
            TextField {
                id: emuPinField
                Kirigami.FormData.label: "Emulator threads:"
                placeholderText: "0-3"
            }
            Label {
                text: "Leave both empty to remove all pinning."
                color: Kirigami.Theme.disabledTextColor
                font: Kirigami.Theme.smallFont
            }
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

        // Overview header: identity on the left, key figures as cards.
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.largeSpacing

            Kirigami.Icon {
                source: "computer"
                implicitWidth: Kirigami.Units.iconSizes.huge
                implicitHeight: implicitWidth
                Layout.alignment: Qt.AlignTop
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.largeSpacing

                    Kirigami.Heading {
                        level: 1
                        text: VmDetails.name
                        elide: Text.ElideRight
                        Layout.maximumWidth: implicitWidth
                        Layout.fillWidth: true
                    }

                    StatusBadge {
                        text: vmState.length > 0 ? vmState : "Unknown"
                        tone: root.stateTone(vmState)
                    }

                    Item { Layout.fillWidth: true }
                }

                Label {
                    text: VmDetails.osType + " guest on " + VmDetails.arch + " with " + VmDetails.firmware + " firmware"
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }

                Kirigami.SelectableLabel {
                    text: VmDetails.uuid
                    font.family: "monospace"
                    color: Kirigami.Theme.disabledTextColor
                    Layout.fillWidth: true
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
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    Label { Kirigami.FormData.label: "Operating System:"; text: VmDetails.osName.length > 0 ? VmDetails.osName : (VmDetails.osType + " / " + VmDetails.arch) }
                    Label { Kirigami.FormData.label: "Firmware:"; text: VmDetails.firmware }
                    Label { Kirigami.FormData.label: "OS type:"; text: VmDetails.osType + " / " + VmDetails.arch }
                    Label { Kirigami.FormData.label: "CPU mode:"; text: VmDetails.cpuMode + (VmDetails.cpuModel.length > 0 ? " (" + VmDetails.cpuModel + ")" : "") }
                    Label { Kirigami.FormData.label: "vCPUs:"; text: VmDetails.vcpus }
                    Label { Kirigami.FormData.label: "Memory:"; text: (VmDetails.memoryKib / 1024).toFixed(0) + " MiB" }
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
                    color: Kirigami.Theme.disabledTextColor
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
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    Label {
                        Kirigami.FormData.label: "Graphics:"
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
                    Label {
                        Kirigami.FormData.label: "Video:"
                        text: {
                            if (VmDetails.videoModel.length === 0) return "None";
                            let s = VmDetails.videoModel;
                            if (VmDetails.videoDetails.length > 0)
                                s += " (" + VmDetails.videoDetails + ")";
                            return s;
                        }
                    }
                    Label { Kirigami.FormData.label: "Sound:"; text: VmDetails.soundModel.length > 0 ? VmDetails.soundModel : "None" }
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
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    visible: VmDetails.tpmModel.length > 0
                    Label { Kirigami.FormData.label: "Model:"; text: VmDetails.tpmModel }
                    Label { Kirigami.FormData.label: "Version:"; text: VmDetails.tpmVersion }
                },

                Label {
                    visible: VmDetails.tpmModel.length === 0
                    text: "No TPM configured"
                    color: Kirigami.Theme.disabledTextColor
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

                    delegate: ColumnLayout {
                        required property int index
                        readonly property string diskTarget: VmDetails.diskTargets[index]
                        id: diskContent
                        Layout.fillWidth: true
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
                                color: Kirigami.Theme.disabledTextColor
                            }
                    }
                },

                Label {
                    visible: VmDetails.diskTargets.length === 0
                    text: "No disks attached"
                    color: Kirigami.Theme.disabledTextColor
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

                    delegate: ColumnLayout {
                        required property int index
                        readonly property string nicMac: VmDetails.netMacs[index]
                        id: nicContent
                        Layout.fillWidth: true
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
                                color: Kirigami.Theme.disabledTextColor
                            }
                    }
                },

                Label {
                    visible: VmDetails.netMacs.length === 0
                    text: "No network interfaces attached"
                    color: Kirigami.Theme.disabledTextColor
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
                    color: Kirigami.Theme.disabledTextColor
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
                                color: Kirigami.Theme.disabledTextColor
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
                    color: Kirigami.Theme.disabledTextColor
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
                    color: Kirigami.Theme.disabledTextColor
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
                            color: Kirigami.Theme.disabledTextColor
                        }
                    }
                },

                Label {
                    visible: VmDetails.serialNames.length === 0
                    text: "No serial ports configured"
                    color: Kirigami.Theme.disabledTextColor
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
                            color: Kirigami.Theme.disabledTextColor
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
                    color: Kirigami.Theme.disabledTextColor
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
                    color: Kirigami.Theme.disabledTextColor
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
                    color: Kirigami.Theme.disabledTextColor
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
                Kirigami.FormLayout {
                    Layout.fillWidth: true
                    Label { Kirigami.FormData.label: "RNG:"; text: VmDetails.rngBackend.length > 0 ? VmDetails.rngBackend : "None" }
                    Label { Kirigami.FormData.label: "Watchdog:"; text: VmDetails.watchdogModel.length > 0 ? VmDetails.watchdogModel + " (" + VmDetails.watchdogAction + ")" : "None" }
                    Label { Kirigami.FormData.label: "Memory balloon:"; text: VmDetails.memballoon.length > 0 ? VmDetails.memballoon : "None" }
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
