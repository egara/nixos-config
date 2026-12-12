{ config, lib, pkgs, c, fontName }:

let
  aiCtlScript = ./ai-stack/ai-ctl.py;
  pythonBin = "${pkgs.python3}/bin/python3";
in
{
  scope = ''
    property bool aiFlmRunning: false
    property bool aiScayleRunning: false
    property bool aiDockerRunning: false
    property var aiDockerRunningServices: []
    property var aiDockerAvailableServices: []
    property var aiFlmModels: []
    property var aiFlmDecisionModels: []
    property int aiTotalRamGb: 0
    property int aiAutoCtx: 8192
    property int aiEffectiveCtx: 8192

    property bool aiPresetFlm: true
    property bool aiPresetScayle: false
    property bool aiPresetDocker: true
    property bool aiPresetActive: false

    property string aiExecMethod: "Distrobox"
    property string aiModel: ""
    property string aiCtxMode: "auto"
    property int aiCustomCtx: 32768
    property string aiDecision: "none"
    property string aiAsr: "none"
    property var aiDockerSelected: []

    function aiAsrLabel(asr) {
      if (asr === "r2t2:1.7b") return "R2T2 (Streaming)";
      if (asr === "whisper-v3:turbo") return "Whisper";
      if (asr === "cohere-transcribe2:nano") return "Cohere Transcribe 2";
      return "";
    }

    property bool aiBusy: false
    property bool aiRefreshingModels: false
    property int aiActiveTab: 0

    function applyAiState(rawText) {
      let trimmed = (rawText || "").trim();
      if (!trimmed) return;
      try {
        let data = JSON.parse(trimmed);
        if (data.config) {
          if (data.config.preset) {
            mainScope.aiPresetFlm = Boolean(data.config.preset.flm);
            mainScope.aiPresetScayle = Boolean(data.config.preset.scayle);
            mainScope.aiPresetDocker = Boolean(data.config.preset.docker);
          }
          if (data.config.flm) {
            mainScope.aiExecMethod = data.config.flm.execMethod || "Distrobox";
            mainScope.aiModel = data.config.flm.model || "";
            mainScope.aiCtxMode = String(data.config.flm.ctxMode || "auto");
            mainScope.aiCustomCtx = Number(data.config.flm.customCtx || 32768);
            let rawDecision = data.config.flm.decision;
            if (rawDecision === true) {
              mainScope.aiDecision = "d3:edge";
            } else if (!rawDecision || rawDecision === "none") {
              mainScope.aiDecision = "none";
            } else {
              mainScope.aiDecision = String(rawDecision);
            }
            let rawAsr = data.config.flm.asr;
            if (rawAsr === true) {
              mainScope.aiAsr = "whisper-v3:turbo";
            } else if (!rawAsr || rawAsr === "none") {
              mainScope.aiAsr = "none";
            } else {
              mainScope.aiAsr = String(rawAsr);
            }
          }
          if (data.config.docker && Array.isArray(data.config.docker.services)) {
            mainScope.aiDockerSelected = data.config.docker.services;
          }
        }
        if (data.status) {
          mainScope.aiFlmRunning = Boolean(data.status.flmRunning);
          mainScope.aiScayleRunning = Boolean(data.status.scayleRunning);
          mainScope.aiDockerRunning = Boolean(data.status.dockerRunning);
          mainScope.aiPresetActive = Boolean(data.status.presetActive);
          mainScope.aiDockerRunningServices = data.status.dockerRunningServices || [];
          mainScope.aiDockerAvailableServices = data.status.dockerAvailableServices || [];
          mainScope.aiFlmModels = data.status.flmModels || [];
          mainScope.aiFlmDecisionModels = data.status.flmDecisionModels || [];
          mainScope.aiTotalRamGb = Number(data.status.totalRamGb || 0);
          mainScope.aiAutoCtx = Number(data.status.autoCtx || 8192);
          mainScope.aiEffectiveCtx = Number(data.status.effectiveCtx || 8192);
        }
      } catch (e) {
        console.log("AI Stack JSON parse error:", e);
      }
    }

    function setAiConfig(patch) {
      if (aiActionProc.running) return;
      aiActionProc.command = ["${pythonBin}", "${aiCtlScript}", "set-config", JSON.stringify(patch)];
      aiActionProc.running = true;
    }

    function toggleAiTarget(target) {
      if (aiActionProc.running) return;
      mainScope.aiBusy = true;
      aiActionProc.command = ["${pythonBin}", "${aiCtlScript}", "toggle", target];
      aiActionProc.running = true;
    }

    function applyAiPreset() {
      if (aiActionProc.running) return;
      mainScope.aiBusy = true;
      aiActionProc.command = ["${pythonBin}", "${aiCtlScript}", "apply"];
      aiActionProc.running = true;
    }

    function refreshAiModels() {
      if (aiActionProc.running) return;
      mainScope.aiRefreshingModels = true;
      aiActionProc.command = ["${pythonBin}", "${aiCtlScript}", "state", "--refresh-models"];
      aiActionProc.running = true;
    }

    function toggleAiDockerService(svcName) {
      if (aiActionProc.running) return;
      let current = mainScope.aiDockerSelected ? mainScope.aiDockerSelected.slice() : [];
      let idx = current.indexOf(svcName);
      let willEnable = idx < 0;
      if (willEnable) {
        current.push(svcName);
      } else {
        current.splice(idx, 1);
      }
      mainScope.aiDockerSelected = current;
      if (mainScope.aiDockerRunning) mainScope.aiBusy = true;
      aiActionProc.command = ["${pythonBin}", "${aiCtlScript}", "docker-select", svcName, willEnable ? "on" : "off"];
      aiActionProc.running = true;
    }

    function toggleAiMagicWorkspace() {
      cmdRunner.command = ["${pythonBin}", "${aiCtlScript}", "magic"];
      cmdRunner.running = true;
    }

    function launchAiAssistant() {
      cmdRunner.command = ["assistant"];
      cmdRunner.running = true;
    }

    Process {
      id: aiStateProc
      command: ["${pythonBin}", "${aiCtlScript}", "state"]
      running: false
      stdout: StdioCollector {
        onStreamFinished: {
          mainScope.applyAiState(this.text);
        }
      }
    }

    Process {
      id: aiActionProc
      running: false
      stdout: StdioCollector {
        onStreamFinished: {
          mainScope.applyAiState(this.text);
          mainScope.aiBusy = false;
          mainScope.aiRefreshingModels = false;
        }
      }
      onExited: function(exitCode, exitStatus) {
        if (exitCode !== 0) {
          mainScope.aiBusy = false;
          mainScope.aiRefreshingModels = false;
        }
      }
    }

    Timer {
      id: aiPollTimer
      interval: 5000
      repeat: true
      running: true
      triggeredOnStart: true
      onTriggered: {
        if (!aiStateProc.running && !aiActionProc.running) {
          aiStateProc.running = true;
        }
      }
    }
  '';

  popupWidth = 390;
  popupHeight = 440;
  openOnHover = true;
  needsKeyboard = true;

  popupContent = ''
    ColumnLayout {
      anchors.fill: parent
      anchors.margins: 14
      spacing: 10

      // Header with title and assistant shortcut
      RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
          text: "AI Stack"
          color: "#${c.base05}"
          font.family: "${fontName}"
          font.pixelSize: 18
          Layout.fillWidth: true
        }

        // Quick-apply saved preset
        Rectangle {
          Layout.preferredHeight: 28
          Layout.preferredWidth: applyRow.implicitWidth + 18
          radius: 8
          color: mainScope.aiPresetActive ? "#33${c.base0D}" : (applyMouse.containsMouse ? "#${c.base03}" : "#${c.base02}")
          border.width: mainScope.aiPresetActive ? 1 : 0
          border.color: "#${c.base0D}"
          opacity: mainScope.aiBusy ? 0.5 : 1.0

          RowLayout {
            id: applyRow
            anchors.centerIn: parent
            spacing: 6

            Text {
              text: "󰐊"
              color: mainScope.aiPresetActive ? "#${c.base0D}" : "#${c.base05}"
              font.family: "${fontName}"
              font.pixelSize: 15
            }

            Text {
              text: "Apply"
              color: mainScope.aiPresetActive ? "#${c.base0D}" : "#${c.base05}"
              font.family: "${fontName}"
              font.pixelSize: 12
              font.bold: true
            }
          }

          MouseArea {
            id: applyMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: !mainScope.aiBusy
            cursorShape: Qt.PointingHandCursor
            onClicked: mainScope.applyAiPreset()
          }
        }

        // Launch AI Desktop Assistant (Caffeine-style icon + label button)
        Rectangle {
          Layout.preferredHeight: 28
          Layout.preferredWidth: assistantRow.implicitWidth + 18
          radius: 8
          color: assistantMouse.containsMouse ? "#${c.base03}" : "#${c.base02}"

          RowLayout {
            id: assistantRow
            anchors.centerIn: parent
            spacing: 6

            Text {
              text: "󰚩"
              color: "#${c.base0D}"
              font.family: "${fontName}"
              font.pixelSize: 15
            }

            Text {
              text: "Assistant"
              color: "#${c.base0D}"
              font.family: "${fontName}"
              font.pixelSize: 12
              font.bold: true
            }
          }

          MouseArea {
            id: assistantMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              root.closePopups();
              mainScope.launchAiAssistant();
            }
          }
        }
      }

      // Segmented tab bar (Control / Config)
      Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 32
        radius: 10
        color: "#${c.base00}"

        RowLayout {
          anchors.fill: parent
          anchors.margins: 3
          spacing: 4

          Repeater {
            model: ["Control", "Config"]

            Rectangle {
              Layout.fillWidth: true
              Layout.fillHeight: true
              radius: 8
              color: mainScope.aiActiveTab === index ? "#${c.base02}" : "transparent"

              Text {
                anchors.centerIn: parent
                text: modelData
                color: mainScope.aiActiveTab === index ? "#${c.base05}" : "#${c.base04}"
                font.family: "${fontName}"
                font.pixelSize: 12
                font.bold: mainScope.aiActiveTab === index
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: mainScope.aiActiveTab = index
              }
            }
          }
        }
      }

      // TAB 0: Control
      ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 10
        visible: mainScope.aiActiveTab === 0

        // FastFlowLM Card
        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: flmCol.implicitHeight + 20
          radius: 12
          color: "#${c.base02}"
          border.width: mainScope.aiFlmRunning ? 1 : 0
          border.color: "#${c.base0D}"

          RowLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 10

            ColumnLayout {
              id: flmCol
              Layout.fillWidth: true
              spacing: 3

              RowLayout {
                spacing: 6
                Rectangle {
                  width: 8
                  height: 8
                  radius: 4
                  color: mainScope.aiFlmRunning ? "#${c.base0D}" : "#${c.base04}"
                }
                Text {
                  text: "FastFlowLM"
                  color: "#${c.base05}"
                  font.family: "${fontName}"
                  font.pixelSize: 13
                  font.bold: true
                }
              }

              Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: mainScope.aiExecMethod + " · " + (mainScope.aiModel === "__asr_only__" ? "ASR only (no LLM)" : (mainScope.aiModel ? mainScope.aiModel : "No model"))
                color: "#${c.base04}"
                font.family: "${fontName}"
                font.pixelSize: 11
              }

              Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: {
                  let asrTxt = mainScope.aiAsrLabel(mainScope.aiAsr);
                  if (mainScope.aiModel === "__asr_only__") {
                    return "Standalone" + (asrTxt ? " · " + asrTxt : "");
                  }
                  let decTxt = (mainScope.aiDecision && mainScope.aiDecision !== "none") ? mainScope.aiDecision : "";
                  return "ctx " + mainScope.aiEffectiveCtx + (decTxt ? " · " + decTxt : "") + (asrTxt ? " · " + asrTxt : "");
                }
                color: "#${c.base04}"
                font.family: "${fontName}"
                font.pixelSize: 11
              }
            }

            Rectangle {
              Layout.preferredWidth: 74
              Layout.preferredHeight: 30
              radius: 9
              color: mainScope.aiFlmRunning ? "#33${c.base0D}" : (flmBtnMouse.containsMouse ? "#${c.base03}" : "transparent")
              border.width: 1
              border.color: mainScope.aiFlmRunning ? "#${c.base0D}" : "#${c.base03}"
              opacity: mainScope.aiBusy ? 0.5 : 1.0

              Text {
                anchors.centerIn: parent
                text: "Enable"
                color: mainScope.aiFlmRunning ? "#${c.base0D}" : "#${c.base05}"
                font.family: "${fontName}"
                font.pixelSize: 12
                font.bold: true
              }

              MouseArea {
                id: flmBtnMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: !mainScope.aiBusy
                cursorShape: Qt.PointingHandCursor
                onClicked: mainScope.toggleAiTarget("flm")
              }
            }
          }
        }

        // SCAYLE Card
        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: scayleCol.implicitHeight + 20
          radius: 12
          color: "#${c.base02}"
          border.width: mainScope.aiScayleRunning ? 1 : 0
          border.color: "#${c.base0D}"

          RowLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 10

            ColumnLayout {
              id: scayleCol
              Layout.fillWidth: true
              spacing: 3

              RowLayout {
                spacing: 6
                Rectangle {
                  width: 8
                  height: 8
                  radius: 4
                  color: mainScope.aiScayleRunning ? "#${c.base0D}" : "#${c.base04}"
                }
                Text {
                  text: "SCAYLE Proxy"
                  color: "#${c.base05}"
                  font.family: "${fontName}"
                  font.pixelSize: 13
                  font.bold: true
                }
              }

              Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: "VPN LLM proxy (make start)"
                color: "#${c.base04}"
                font.family: "${fontName}"
                font.pixelSize: 11
              }
            }

            Rectangle {
              Layout.preferredWidth: 74
              Layout.preferredHeight: 30
              radius: 9
              color: mainScope.aiScayleRunning ? "#33${c.base0D}" : (scayleBtnMouse.containsMouse ? "#${c.base03}" : "transparent")
              border.width: 1
              border.color: mainScope.aiScayleRunning ? "#${c.base0D}" : "#${c.base03}"
              opacity: mainScope.aiBusy ? 0.5 : 1.0

              Text {
                anchors.centerIn: parent
                text: "Enable"
                color: mainScope.aiScayleRunning ? "#${c.base0D}" : "#${c.base05}"
                font.family: "${fontName}"
                font.pixelSize: 12
                font.bold: true
              }

              MouseArea {
                id: scayleBtnMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: !mainScope.aiBusy
                cursorShape: Qt.PointingHandCursor
                onClicked: mainScope.toggleAiTarget("scayle")
              }
            }
          }
        }

        // Docker Card
        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: dockerCol.implicitHeight + 20
          radius: 12
          color: "#${c.base02}"
          border.width: mainScope.aiDockerRunning ? 1 : 0
          border.color: "#${c.base0D}"

          RowLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 10

            ColumnLayout {
              id: dockerCol
              Layout.fillWidth: true
              spacing: 3

              RowLayout {
                spacing: 6
                Rectangle {
                  width: 8
                  height: 8
                  radius: 4
                  color: mainScope.aiDockerRunning ? "#${c.base0D}" : "#${c.base04}"
                }
                Text {
                  text: "Docker Services"
                  color: "#${c.base05}"
                  font.family: "${fontName}"
                  font.pixelSize: 13
                  font.bold: true
                }
              }

              Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: {
                  if (mainScope.aiDockerRunning) {
                    return "Running: " + mainScope.aiDockerRunningServices.join(", ");
                  }
                  if (mainScope.aiDockerSelected && mainScope.aiDockerSelected.length > 0) {
                    return "Selected: " + mainScope.aiDockerSelected.join(", ");
                  }
                  return "No services selected (set in Config)";
                }
                color: "#${c.base04}"
                font.family: "${fontName}"
                font.pixelSize: 11
              }
            }

            Rectangle {
              property bool canToggle: mainScope.aiDockerRunning || (mainScope.aiDockerSelected && mainScope.aiDockerSelected.length > 0)
              Layout.preferredWidth: 74
              Layout.preferredHeight: 30
              radius: 9
              color: !canToggle ? "transparent" : (mainScope.aiDockerRunning ? "#33${c.base0D}" : (dockerBtnMouse.containsMouse ? "#${c.base03}" : "transparent"))
              border.width: 1
              border.color: !canToggle ? "#${c.base03}" : (mainScope.aiDockerRunning ? "#${c.base0D}" : "#${c.base03}")
              opacity: (mainScope.aiBusy || !canToggle) ? 0.5 : 1.0

              Text {
                anchors.centerIn: parent
                text: "Enable"
                color: mainScope.aiDockerRunning ? "#${c.base0D}" : "#${c.base05}"
                font.family: "${fontName}"
                font.pixelSize: 12
                font.bold: true
              }

              MouseArea {
                id: dockerBtnMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: !mainScope.aiBusy && parent.canToggle
                cursorShape: parent.canToggle ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: mainScope.toggleAiTarget("docker")
              }
            }
          }
        }

        Item { Layout.fillHeight: true }

        Text {
          Layout.alignment: Qt.AlignHCenter
          text: mainScope.aiBusy ? "Applying changes..." : "FLM & SCAYLE terminals open in special:magic"
          color: mainScope.aiBusy ? "#${c.base0A}" : "#${c.base04}"
          font.family: "${fontName}"
          font.pixelSize: 11
        }
      }

      // TAB 1: Config
      Flickable {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentWidth: width
        contentHeight: configCol.implicitHeight + 6
        visible: mainScope.aiActiveTab === 1
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
          id: configCol
          width: parent.width
          spacing: 10

          // Quick Apply preset targets
          Text {
            text: "Quick Apply Targets"
            color: "#${c.base05}"
            font.family: "${fontName}"
            font.pixelSize: 12
            font.bold: true
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
              Layout.fillWidth: true
              Layout.preferredHeight: 28
              radius: 8
              color: mainScope.aiPresetFlm ? "#${c.base0D}" : "#${c.base02}"

              Text {
                anchors.centerIn: parent
                text: (mainScope.aiPresetFlm ? "✓ " : "") + "FLM"
                color: mainScope.aiPresetFlm ? "#${c.base00}" : "#${c.base05}"
                font.family: "${fontName}"
                font.pixelSize: 11
                font.bold: mainScope.aiPresetFlm
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  mainScope.aiPresetFlm = !mainScope.aiPresetFlm;
                  mainScope.setAiConfig({ preset: { flm: mainScope.aiPresetFlm } });
                }
              }
            }

            Rectangle {
              Layout.fillWidth: true
              Layout.preferredHeight: 28
              radius: 8
              color: mainScope.aiPresetScayle ? "#${c.base0D}" : "#${c.base02}"

              Text {
                anchors.centerIn: parent
                text: (mainScope.aiPresetScayle ? "✓ " : "") + "SCAYLE"
                color: mainScope.aiPresetScayle ? "#${c.base00}" : "#${c.base05}"
                font.family: "${fontName}"
                font.pixelSize: 11
                font.bold: mainScope.aiPresetScayle
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  mainScope.aiPresetScayle = !mainScope.aiPresetScayle;
                  mainScope.setAiConfig({ preset: { scayle: mainScope.aiPresetScayle } });
                }
              }
            }

            Rectangle {
              Layout.fillWidth: true
              Layout.preferredHeight: 28
              radius: 8
              color: mainScope.aiPresetDocker ? "#${c.base0D}" : "#${c.base02}"

              Text {
                anchors.centerIn: parent
                text: (mainScope.aiPresetDocker ? "✓ " : "") + "Docker"
                color: mainScope.aiPresetDocker ? "#${c.base00}" : "#${c.base05}"
                font.family: "${fontName}"
                font.pixelSize: 11
                font.bold: mainScope.aiPresetDocker
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  mainScope.aiPresetDocker = !mainScope.aiPresetDocker;
                  mainScope.setAiConfig({ preset: { docker: mainScope.aiPresetDocker } });
                }
              }
            }
          }

          // Execution method
          Text {
            text: "FLM Execution"
            color: "#${c.base05}"
            font.family: "${fontName}"
            font.pixelSize: 12
            font.bold: true
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
              model: ["Distrobox", "Native"]

              Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                radius: 8
                color: mainScope.aiExecMethod === modelData ? "#${c.base0D}" : "#${c.base02}"

                Text {
                  anchors.centerIn: parent
                  text: modelData
                  color: mainScope.aiExecMethod === modelData ? "#${c.base00}" : "#${c.base05}"
                  font.family: "${fontName}"
                  font.pixelSize: 12
                  font.bold: mainScope.aiExecMethod === modelData
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (mainScope.aiExecMethod !== modelData) {
                      mainScope.aiExecMethod = modelData;
                      mainScope.setAiConfig({ flm: { execMethod: modelData } });
                    }
                  }
                }
              }
            }
          }

          // LLM Model selector
          RowLayout {
            Layout.fillWidth: true

            Text {
              text: "LLM Model"
              color: "#${c.base05}"
              font.family: "${fontName}"
              font.pixelSize: 12
              font.bold: true
            }

            Item { Layout.fillWidth: true }

            Rectangle {
              Layout.preferredHeight: 22
              Layout.preferredWidth: refLbl.implicitWidth + 12
              radius: 6
              color: "#${c.base02}"

              Text {
                id: refLbl
                anchors.centerIn: parent
                text: mainScope.aiRefreshingModels ? "Loading..." : "󰑐 Refresh"
                color: "#${c.base0D}"
                font.family: "${fontName}"
                font.pixelSize: 11
              }

              MouseArea {
                anchors.fill: parent
                enabled: !mainScope.aiRefreshingModels
                cursorShape: Qt.PointingHandCursor
                onClicked: mainScope.refreshAiModels()
              }
            }
          }

          Flow {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
              model: mainScope.aiFlmModels

              Rectangle {
                width: modelLbl.implicitWidth + 14
                height: 26
                radius: 8
                color: mainScope.aiModel === modelData ? "#${c.base0D}" : "#${c.base02}"

                Text {
                  id: modelLbl
                  anchors.centerIn: parent
                  text: modelData
                  color: mainScope.aiModel === modelData ? "#${c.base00}" : "#${c.base05}"
                  font.family: "${fontName}"
                  font.pixelSize: 11
                  font.bold: mainScope.aiModel === modelData
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    mainScope.aiModel = modelData;
                    mainScope.setAiConfig({ flm: { model: modelData } });
                  }
                }
              }
            }

            // Standalone ASR mode without loading an LLM
            Rectangle {
              width: asrOnlyLbl.implicitWidth + 14
              height: 26
              radius: 8
              color: mainScope.aiModel === "__asr_only__" ? "#${c.base0D}" : "#${c.base02}"

              Text {
                id: asrOnlyLbl
                anchors.centerIn: parent
                text: "ASR only (no LLM)"
                color: mainScope.aiModel === "__asr_only__" ? "#${c.base00}" : "#${c.base05}"
                font.family: "${fontName}"
                font.pixelSize: 11
                font.bold: mainScope.aiModel === "__asr_only__"
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  mainScope.aiModel = "__asr_only__";
                  if (mainScope.aiAsr === "none") {
                    mainScope.aiAsr = "r2t2:1.7b";
                    mainScope.setAiConfig({ flm: { model: "__asr_only__", asr: "r2t2:1.7b" } });
                  } else {
                    mainScope.setAiConfig({ flm: { model: "__asr_only__" } });
                  }
                }
              }
            }
          }

          // Decision model selector (None / installed d3:* models)
          Text {
            text: "Decision Model"
            color: "#${c.base05}"
            font.family: "${fontName}"
            font.pixelSize: 12
            font.bold: true
            visible: mainScope.aiModel !== "__asr_only__"
          }

          Flow {
            Layout.fillWidth: true
            spacing: 6
            visible: mainScope.aiModel !== "__asr_only__"

            Repeater {
              model: ["none"].concat(mainScope.aiFlmDecisionModels)

              Rectangle {
                property bool isSelected: mainScope.aiDecision === modelData
                width: decLbl.implicitWidth + 14
                height: 26
                radius: 8
                color: isSelected ? "#${c.base0D}" : "#${c.base02}"

                Text {
                  id: decLbl
                  anchors.centerIn: parent
                  text: (parent.isSelected ? "✓ " : "") + (modelData === "none" ? "None" : modelData)
                  color: parent.isSelected ? "#${c.base00}" : "#${c.base05}"
                  font.family: "${fontName}"
                  font.pixelSize: 11
                  font.bold: parent.isSelected
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (mainScope.aiDecision !== modelData) {
                      mainScope.aiDecision = modelData;
                      mainScope.setAiConfig({ flm: { decision: modelData } });
                    }
                  }
                }
              }
            }
          }

          // ASR model selector (None / Whisper / R2T2 Streaming / Cohere Transcribe 2)
          Text {
            text: "ASR Model"
            color: "#${c.base05}"
            font.family: "${fontName}"
            font.pixelSize: 12
            font.bold: true
          }

          Flow {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
              model: [
                { key: "none", label: "None" },
                { key: "whisper-v3:turbo", label: "Whisper" },
                { key: "r2t2:1.7b", label: "R2T2 · Stream" },
                { key: "cohere-transcribe2:nano", label: "Cohere Transcribe 2" }
              ]

              Rectangle {
                property bool disabledInAsrOnly: mainScope.aiModel === "__asr_only__" && modelData.key === "none"
                width: asrLbl.implicitWidth + 14
                height: 26
                radius: 8
                color: mainScope.aiAsr === modelData.key ? "#${c.base0D}" : "#${c.base02}"
                opacity: disabledInAsrOnly ? 0.4 : 1.0

                Text {
                  id: asrLbl
                  anchors.centerIn: parent
                  text: (mainScope.aiAsr === modelData.key ? "✓ " : "") + modelData.label
                  color: mainScope.aiAsr === modelData.key ? "#${c.base00}" : "#${c.base05}"
                  font.family: "${fontName}"
                  font.pixelSize: 11
                  font.bold: mainScope.aiAsr === modelData.key
                }

                MouseArea {
                  anchors.fill: parent
                  enabled: !parent.disabledInAsrOnly
                  cursorShape: parent.disabledInAsrOnly ? Qt.ArrowCursor : Qt.PointingHandCursor
                  onClicked: {
                    if (mainScope.aiAsr !== modelData.key) {
                      mainScope.aiAsr = modelData.key;
                      mainScope.setAiConfig({ flm: { asr: modelData.key } });
                    }
                  }
                }
              }
            }
          }

          // Context length
          RowLayout {
            Layout.fillWidth: true
            visible: mainScope.aiModel !== "__asr_only__"
            Text {
              text: "Context Length"
              color: "#${c.base05}"
              font.family: "${fontName}"
              font.pixelSize: 12
              font.bold: true
            }
            Item { Layout.fillWidth: true }
            Text {
              text: "Effective: " + mainScope.aiEffectiveCtx
              color: "#${c.base04}"
              font.family: "${fontName}"
              font.pixelSize: 11
            }
          }

          Flow {
            Layout.fillWidth: true
            spacing: 6
            visible: mainScope.aiModel !== "__asr_only__"

            Repeater {
              model: [
                { key: "auto", label: "Auto" },
                { key: "8192", label: "8K" },
                { key: "16384", label: "16K" },
                { key: "24576", label: "24K" },
                { key: "32768", label: "32K" },
                { key: "65536", label: "64K" },
                { key: "custom", label: "Custom" }
              ]

              Rectangle {
                width: ctxLbl.implicitWidth + 14
                height: 26
                radius: 8
                color: mainScope.aiCtxMode === modelData.key ? "#${c.base0D}" : "#${c.base02}"

                Text {
                  id: ctxLbl
                  anchors.centerIn: parent
                  text: modelData.key === "auto" ? ("Auto (" + mainScope.aiAutoCtx + ")") : modelData.label
                  color: mainScope.aiCtxMode === modelData.key ? "#${c.base00}" : "#${c.base05}"
                  font.family: "${fontName}"
                  font.pixelSize: 11
                  font.bold: mainScope.aiCtxMode === modelData.key
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    mainScope.aiCtxMode = modelData.key;
                    mainScope.setAiConfig({ flm: { ctxMode: modelData.key } });
                  }
                }
              }
            }
          }

          // Custom context input row
          RowLayout {
            Layout.fillWidth: true
            spacing: 6
            visible: mainScope.aiModel !== "__asr_only__" && mainScope.aiCtxMode === "custom"

            Rectangle {
              Layout.fillWidth: true
              Layout.preferredHeight: 28
              radius: 8
              color: "#${c.base00}"
              border.width: 1
              border.color: customCtxInput.activeFocus ? "#${c.base0D}" : "#${c.base03}"

              TextInput {
                id: customCtxInput
                anchors.fill: parent
                anchors.margins: 6
                verticalAlignment: TextInput.AlignVCenter
                color: "#${c.base05}"
                font.family: "${fontName}"
                font.pixelSize: 12
                text: String(mainScope.aiCustomCtx)
                validator: IntValidator { bottom: 512; top: 1048576 }
                onAccepted: {
                  let val = parseInt(text);
                  if (!isNaN(val) && val >= 512) {
                    mainScope.aiCustomCtx = val;
                    mainScope.setAiConfig({ flm: { ctxMode: "custom", customCtx: val } });
                  }
                }
              }
            }

            Rectangle {
              Layout.preferredWidth: 58
              Layout.preferredHeight: 28
              radius: 8
              color: "#${c.base0D}"

              Text {
                anchors.centerIn: parent
                text: "Save"
                color: "#${c.base00}"
                font.family: "${fontName}"
                font.pixelSize: 11
                font.bold: true
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  let val = parseInt(customCtxInput.text);
                  if (!isNaN(val) && val >= 512) {
                    mainScope.aiCustomCtx = val;
                    mainScope.setAiConfig({ flm: { ctxMode: "custom", customCtx: val } });
                  }
                }
              }
            }
          }

          // Docker Compose services
          RowLayout {
            Layout.fillWidth: true
            Text {
              text: "Docker Services"
              color: "#${c.base05}"
              font.family: "${fontName}"
              font.pixelSize: 12
              font.bold: true
            }
            Item { Layout.fillWidth: true }
            Text {
              text: (mainScope.aiDockerSelected ? mainScope.aiDockerSelected.length : 0) + " selected"
              color: "#${c.base04}"
              font.family: "${fontName}"
              font.pixelSize: 11
            }
          }

          Flow {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
              model: mainScope.aiDockerAvailableServices

              Rectangle {
                property bool isSelected: mainScope.aiDockerSelected && mainScope.aiDockerSelected.indexOf(modelData) >= 0
                property bool isRunning: mainScope.aiDockerRunningServices && mainScope.aiDockerRunningServices.indexOf(modelData) >= 0
                width: svcRow.implicitWidth + 14
                height: 26
                radius: 8
                color: isSelected ? "#${c.base0D}" : "#${c.base02}"

                RowLayout {
                  id: svcRow
                  anchors.centerIn: parent
                  spacing: 5

                  Rectangle {
                    width: 6
                    height: 6
                    radius: 3
                    visible: parent.parent.isRunning
                    color: parent.parent.isSelected ? "#${c.base00}" : "#${c.base0B}"
                  }

                  Text {
                    text: (parent.parent.isSelected ? "✓ " : "") + modelData
                    color: parent.parent.isSelected ? "#${c.base00}" : "#${c.base05}"
                    font.family: "${fontName}"
                    font.pixelSize: 11
                    font.bold: parent.parent.isSelected
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: mainScope.toggleAiDockerService(modelData)
                }
              }
            }
          }
        }
      }
    }
  '';

  widget = ''
    Rectangle {
      Layout.preferredHeight: 32
      Layout.preferredWidth: 34
      radius: 12
      color: (root.activePopup === "aiStack") ? "#E6${c.base02}" : "#CC${c.base01}"

      Text {
        anchors.centerIn: parent
        text: "󰧑"
        color: {
          if (mainScope.aiBusy) return "#${c.base0A}";
          if (mainScope.aiFlmRunning || mainScope.aiScayleRunning || mainScope.aiDockerRunning) return "#${c.base0D}";
          return "#${c.base05}";
        }
        font.family: "${fontName}"
        font.pixelSize: 20
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.togglePopup("aiStack", true)
      }
    }
  '';
}
