{ config, lib, pkgs, c, fontName }:
{
  popup = ''
    PopupWindow {
        id: batteryPopup
        anchor.window: root
        anchor.rect.x: root.width - 10
        anchor.rect.y: root.height
        anchor.rect.width: 1
        anchor.rect.height: 1
        anchor.edges: Edges.Bottom | Edges.Right
        visible: root.activePopup === "battery" || popupContent.opacity > 0
        implicitWidth: 440
        implicitHeight: hasChargeLimit ? 250 : 198
        color: "transparent"
        property int chargeLimit: 100
        property bool hasChargeLimit: false
        // Energy samples {t, e} taken while discharging, to derive a drain rate
        property var drainSamples: []

        // Dynamic detection of hardware charge limit via sysfs
        Process {
            id: chargeLimitProc
            command: ["sh", "-c", "cat /sys/class/power_supply/BAT*/charge_control_end_threshold /sys/class/power_supply/BAT*/charge_stop_threshold 2>/dev/null | head -n 1"]
            running: false
            stdout: StdioCollector {
                onStreamFinished: {
                    let val = parseInt(text.trim());
                    if (!isNaN(val) && val > 0 && val < 100) {
                        batteryPopup.chargeLimit = val;
                        batteryPopup.hasChargeLimit = true;
                    } else {
                        batteryPopup.hasChargeLimit = false;
                        batteryPopup.chargeLimit = 100;
                    }
                }
            }
        }

        Connections {
            target: root
            function onActivePopupChanged() {
                if (root.activePopup === "battery") {
                    chargeLimitProc.running = true;
                }
            }
        }

        Component.onCompleted: {
            chargeLimitProc.running = true;
        }

        // Some batteries (this HP one included) stop reporting current while
        // discharging, so UPower sees 0 W and cannot estimate time left. We
        // track energy ourselves to derive the average drain rate over time.
        Timer {
            id: drainSampler
            interval: 30000
            triggeredOnStart: true
            repeat: true
            running: UPower.displayDevice != null && UPower.displayDevice.state === 2
            onTriggered: {
                let dev = UPower.displayDevice;
                if (!dev || dev.state !== 2) {
                    batteryPopup.drainSamples = [];
                    return;
                }
                let now = Date.now();
                let samples = batteryPopup.drainSamples.filter(s => now - s.t < 600000);
                samples.push({ t: now, e: dev.energy });
                batteryPopup.drainSamples = samples;
            }
        }

        // Helper functions
        function getRealBatteryHealth() {
            let h = UPower.displayDevice != null ? UPower.displayDevice.healthPercentage : 0;
            if (h > 0) return Math.round(h) + "%";
            for (let i = 0; i < UPower.devices.values.length; i++) {
                let d = UPower.devices.values[i];
                if (d.type === 2 && d.healthPercentage > 0) return Math.round(d.healthPercentage) + "%";
            }
            return "Unknown";
        }
        
        function getRealBatteryCapacity() {
            let cap = UPower.displayDevice != null ? UPower.displayDevice.energyCapacity : 0;
            if (cap > 0) return cap.toFixed(1) + " Wh";
            for (let i = 0; i < UPower.devices.values.length; i++) {
                let d = UPower.devices.values[i];
                if (d.type === 2 && d.energyCapacity > 0) return d.energyCapacity.toFixed(1) + " Wh";
            }
            return "Unknown";
        }
        
        function getBatteryStateString() {
            if (!UPower.displayDevice) return "Unknown";
            
            // Detect hardware charge limit dynamically when active
            if (batteryPopup.hasChargeLimit) {
                let curPercent = Math.round(UPower.displayDevice.percentage * 100);
                if (curPercent >= (batteryPopup.chargeLimit - 1) && (UPower.displayDevice.state === 5 || UPower.displayDevice.state === 4)) {
                    return "Limit Reached";
                }
            }
            
            switch(UPower.displayDevice.state) {
                case 1: return "Charging";
                case 2: return "Discharging";
                case 3: return "Empty";
                case 4: return "Fully Charged";
                case 5: return "Pending Charge";
                case 6: return "Pending Discharge";
                default: return "Unknown";
            }
        }
        
        function getTimeRemaining() {
            if (!UPower.displayDevice) return "N/A";
            let dev = UPower.displayDevice;
            let seconds = dev.state === 1 ? dev.timeToFull : dev.timeToEmpty;            // UPower may not have computed an estimate yet (freshly unplugged or
            // no accumulated statistics), so derive it from the current drain
            if (seconds <= 0 && Math.abs(dev.changeRate) > 0.1) {
                if (dev.state === 1) {
                    seconds = Math.max(dev.energyCapacity - dev.energy, 0) / Math.abs(dev.changeRate) * 3600;
                } else if (dev.state === 2) {
                    seconds = dev.energy / Math.abs(dev.changeRate) * 3600;
                }
            }
            // Last resort: observed drain rate from our own energy samples
            if (seconds <= 0 && dev.state === 2) seconds = batteryPopup.getDrainEstimateSeconds();
            if (seconds <= 0) return "N/A";
            let hours = Math.floor(seconds / 3600);
            let minutes = Math.floor((seconds % 3600) / 60);
            if (hours > 0) return hours + "h " + minutes + "m";
            return minutes + "m";
        }

        function getDrainEstimateSeconds() {
            let samples = batteryPopup.drainSamples;
            if (samples.length < 2) return 0;
            let first = samples[0];
            let last = samples[samples.length - 1];
            let hours = (last.t - first.t) / 3600000;
            let consumed = first.e - last.e;
            // Discard implausible readings (noise, sensor glitches, recharge)
            if (hours <= 0 || consumed <= 0) return 0;
            let rateW = consumed / hours;
            if (rateW < 1) return 0;
            return last.e / rateW * 3600;
        }

        // Label clarifies what the time refers to, since the same card shows
        // time to full charge or time left depending on the power state
        function getTimeLabel() {
            if (!UPower.displayDevice) return "Time";
            if (UPower.displayDevice.state === 1) return "To Full";
            if (UPower.displayDevice.state === 2) return "Time Left";
            return "Time";
        }

        HyprlandFocusGrab {
            active: root.activePopup === "battery"
            windows: [batteryPopup, root]
            onCleared: root.closePopup("battery")
        }

        Item {
            id: popupContent
            width: parent.width
            height: parent.height
            
            opacity: root.activePopup === "battery" ? 1 : 0
            y: root.activePopup === "battery" ? 0 : -20
            
            Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: 250; easing.type: Easing.OutBack } }

            // The background color providing the pixels
            Rectangle {
                id: bgSourceBattery
                anchors.fill: parent
                color: "#F0${c.base01}"
                visible: false
            }

            // The mask shape (Body + Beak)
            Item {
                id: bgMaskBattery
                anchors.fill: parent
                visible: false

                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: 12
                    radius: 16
                    color: "black"
                }

                Rectangle {
                    width: 20
                    height: 20
                    color: "black"
                    rotation: 45
                    y: 2
                    anchors.right: parent.right
                    anchors.rightMargin: 150 // Aligned with battery widget
                }
            }

            // The final masked background
            OpacityMask {
                anchors.fill: parent
                source: bgSourceBattery
                maskSource: bgMaskBattery
            }


            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                anchors.topMargin: 28
                spacing: 12

                // Top Row: Icon, Status, Close
                RowLayout {
                    Layout.fillWidth: true
                    
                    Text {
                        text: ""
                        color: "#${c.base0D}" // Cyan
                        font.family: "${fontName}"
                        font.pixelSize: 22
                    }
                    
                    Text {
                        text: "<font color='#${c.base05}'><b>" + (UPower.displayDevice != null ? Math.round(UPower.displayDevice.percentage * 100) : 0) + "%</b></font> <font color='#${c.base04}'>" + batteryPopup.getBatteryStateString() + "</font>"
                        font.family: "${fontName}"
                        font.pixelSize: 18
                        textFormat: Text.RichText
                        Layout.fillWidth: true
                        Layout.leftMargin: 6
                    }
                    
                }

                // Middle Row: Cards
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 60
                        radius: 10
                        color: "#${c.base02}"
                        
                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                text: "Health"
                                color: "#${c.base0D}"
                                font.family: "${fontName}"
                                font.pixelSize: 14
                                Layout.alignment: Qt.AlignHCenter
                            }
                            Text {
                                text: batteryPopup.getRealBatteryHealth()
                                color: "#${c.base05}"
                                font.family: "${fontName}"
                                font.bold: true
                                font.pixelSize: 20
                                Layout.alignment: Qt.AlignHCenter
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 60
                        radius: 10
                        color: "#${c.base02}"
                        
                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                text: "Capacity"
                                color: "#${c.base0D}"
                                font.family: "${fontName}"
                                font.pixelSize: 14
                                Layout.alignment: Qt.AlignHCenter
                            }
                            Text {
                                text: batteryPopup.getRealBatteryCapacity()
                                color: "#${c.base05}"
                                font.family: "${fontName}"
                                font.bold: true
                                font.pixelSize: 20
                                Layout.alignment: Qt.AlignHCenter
                            }
                        }
                    }
                    
                    // Time Remaining Card
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 60
                        radius: 10
                        color: "#${c.base02}"
                        
                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                text: batteryPopup.getTimeLabel()
                                color: "#${c.base0D}"
                                font.family: "${fontName}"
                                font.pixelSize: 14
                                Layout.alignment: Qt.AlignHCenter
                            }
                            Text {
                                text: batteryPopup.getTimeRemaining()
                                color: "#${c.base05}"
                                font.family: "${fontName}"
                                font.bold: true
                                font.pixelSize: 20
                                Layout.alignment: Qt.AlignHCenter
                            }
                        }
                    }
                }

                // Charge Limit Card (only shown when a hardware threshold exists and is active)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: batteryPopup.hasChargeLimit ? 40 : 0
                    visible: batteryPopup.hasChargeLimit
                    radius: 10
                    color: "#${c.base02}"
                    
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        Text {
                            text: "Hardware Charge Limit"
                            color: "#${c.base0D}"
                            font.family: "${fontName}"
                            font.pixelSize: 14
                            Layout.fillWidth: true
                        }
                        Text {
                            text: batteryPopup.chargeLimit + "%"
                            color: "#${c.base05}"
                            font.family: "${fontName}"
                            font.bold: true
                            font.pixelSize: 16
                        }
                    }
                }

                // Bottom Row: Power Profiles
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    spacing: 6
                    
                    Repeater {
                        model: [
                            { name: "Power Saver", cmd: "power-saver-mode", enumVal: 0 },
                            { name: "Balanced", cmd: "balanced-mode", enumVal: 1 },
                            { name: "Performance", cmd: "performance-mode", enumVal: 2 }
                        ]
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 20
                            color: PowerProfiles.profile === modelData.enumVal ? "#${c.base0D}" : 
                                   (profileArea.containsMouse ? "#${c.base03}" : "#${c.base02}")
                            
                            Text {
                                anchors.centerIn: parent
                                text: modelData.name
                                color: PowerProfiles.profile === modelData.enumVal ? "#${c.base00}" : "#${c.base04}"
                                font.family: "${fontName}"
                                font.pixelSize: 14
                                font.bold: PowerProfiles.profile === modelData.enumVal
                            }
                            
                            MouseArea {
                                id: profileArea
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: {
                                    mainScope.progressOsdType = "Power Profile";
                                    mainScope.progressOsdValue = modelData.enumVal;
                                    mainScope.progressOsdText = modelData.name;
                                    mainScope.progressOsdVisible = true;
                                    progressOsdTimer.restart();
                                    profileProc.exec(["sh", "-c", modelData.cmd]);
                                }
                            }
                            Process {
                                id: profileProc
                            }
                        }
                    }
                }
            }

            // Hover tracker using HoverHandler (Qt 6)
            HoverHandler {
                id: popupHoverBattery
                onHoveredChanged: {
                    if (hovered) {
                        root.batteryHovering = true;
                        batteryCloseTimer.stop();
                    } else {
                        root.batteryHovering = false;
                        batteryCloseTimer.start();
                    }
                }
            }
            
            Timer {
                id: batteryCloseTimer
                interval: 400
                repeat: false
                onTriggered: if (!root.batteryHovering) root.closePopup("battery")
            }
        }
    }
  '';

  widget = ''
    // Battery Widget (DMS Pill Style)
    Rectangle {
        id: batteryWidgetContainer
        property bool showPercent: UPower.displayDevice != null && UPower.displayDevice.state !== 4 && UPower.displayDevice.state !== 5
        color: hoverBattery.hovered ? "#${c.base03}" : (root.activePopup === "battery" ? "#E6${c.base02}" : "#CC${c.base01}")
        radius: 12 // Fully rounded pill
        Layout.preferredHeight: 32
        Layout.preferredWidth: showPercent ? 62 : 36
        visible: UPower.displayDevice != null && UPower.displayDevice.isPresent
        
        // Smooth transition for width changes
        Behavior on Layout.preferredWidth { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
        
        RowLayout {
            anchors.centerIn: parent
            spacing: 4
            Text {
                text: (UPower.displayDevice != null && UPower.displayDevice.state === 1) ? "⚡" : 
                      (UPower.displayDevice != null && (UPower.displayDevice.state === 4 || UPower.displayDevice.state === 5)) ? "󰚥" : "🔋"
                color: {
                    if (!UPower.displayDevice) return "#${c.base05}";
                    let s = UPower.displayDevice.state;
                    if (s === 1) return "#${c.base0A}"; // Yellow when actively charging
                    if (s === 4 || s === 5) return "#${c.base05}"; // Standard button color when plugged in
                    if (UPower.displayDevice.percentage < 0.2) return "#${c.base08}"; // Red when low
                    return "#${c.base0B}"; // Green when discharging
                }
                font.pixelSize: {
                    if (!UPower.displayDevice) return 14;
                    let s = UPower.displayDevice.state;
                    if (s === 4 || s === 5) return 15;
                    if (s === 1) return 14;
                    return 14;
                }
                font.family: "${fontName}"
            }
            Text {
                text: UPower.displayDevice != null ? Math.round(UPower.displayDevice.percentage * 100) + "%" : ""
                visible: batteryWidgetContainer.showPercent
                color: "#${c.base05}"
                font.family: "${fontName}"
                font.pixelSize: 14
                font.bold: true
            }
        }

        // Hover tracker using HoverHandler (Qt 6)
        HoverHandler {
            id: hoverBattery
            onHoveredChanged: {
                if (hovered) {
                    root.batteryHovering = true;
                    batteryCloseTimerWidget.stop();
                    batteryOpenTimer.start();
                } else {
                    root.batteryHovering = false;
                    batteryOpenTimer.stop();
                    batteryCloseTimerWidget.start();
                }
            }
        }
        
        Timer {
            id: batteryOpenTimer
            interval: 200
            repeat: false
            onTriggered: root.openPopup("battery")
        }
        
        Timer {
            id: batteryCloseTimerWidget
            interval: 400
            repeat: false
            onTriggered: if (!root.batteryHovering) root.closePopup("battery")
        }
    }
  '';
}
