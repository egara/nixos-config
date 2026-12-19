{ config, lib, pkgs, c, fontName }:

let
  vpnCtlScript = ./sic-vpn-stack/sic-vpn-ctl.py;
  pythonBin = "${pkgs.python3}/bin/python3";
in
{
  scope = ''
    property bool sicVpnConnected: false
    property string sicVpnIp: ""
    property bool sicVpnBusy: false
    property int sicVpnActiveTab: 0

    property string sicVpnPkcs12Pass: ""
    property string sicVpnUsername: ""
    property string sicVpnPassword: ""

    function applySicVpnState(rawText) {
      let trimmed = (rawText || "").trim();
      if (!trimmed) return;
      try {
        let data = JSON.parse(trimmed);
        if (data.config) {
          mainScope.sicVpnPkcs12Pass = data.config.pkcs12Pass || "";
          mainScope.sicVpnUsername = data.config.username || "";
          mainScope.sicVpnPassword = data.config.password || "";
        }
        if (data.status) {
          mainScope.sicVpnConnected = Boolean(data.status.connected);
          mainScope.sicVpnIp = data.status.ip || "";
        }
      } catch (e) {
        console.log("SicVPN JSON parse error:", e);
      }
    }

    function setSicVpnConfig(patch) {
      if (sicVpnActionProc.running) return;
      sicVpnActionProc.command = ["${pythonBin}", "${vpnCtlScript}", "set-config", JSON.stringify(patch)];
      sicVpnActionProc.running = true;
    }

    function toggleSicVpn() {
      if (sicVpnActionProc.running) return;
      mainScope.sicVpnBusy = true;
      sicVpnActionProc.command = ["${pythonBin}", "${vpnCtlScript}", "apply"];
      sicVpnActionProc.running = true;
    }

    Process {
      id: sicVpnStateProc
      command: ["${pythonBin}", "${vpnCtlScript}", "state"]
      running: false
      stdout: StdioCollector {
        onStreamFinished: {
          mainScope.applySicVpnState(this.text);
        }
      }
    }

    Process {
      id: sicVpnActionProc
      running: false
      stdout: StdioCollector {
        onStreamFinished: {
          mainScope.applySicVpnState(this.text);
          mainScope.sicVpnBusy = false;
        }
      }
      onExited: function(exitCode, exitStatus) {
        if (exitCode !== 0) {
          mainScope.sicVpnBusy = false;
        }
      }
    }

    Timer {
      id: sicVpnPollTimer
      interval: 5000
      repeat: true
      running: true
      triggeredOnStart: true
      onTriggered: {
        if (!sicVpnStateProc.running && !sicVpnActionProc.running) {
          sicVpnStateProc.running = true;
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

      // Header with title and apply shortcut
      RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
          text: "Work VPN"
          color: "#${c.base05}"
          font.family: "${fontName}"
          font.pixelSize: 18
          Layout.fillWidth: true
        }

        // Quick-apply the saved connection
        Rectangle {
          Layout.preferredHeight: 28
          Layout.preferredWidth: sicVpnApplyRow.implicitWidth + 18
          radius: 8
          color: mainScope.sicVpnConnected ? "#33${c.base0D}" : (sicVpnApplyMouse.containsMouse ? "#${c.base03}" : "#${c.base02}")
          border.width: mainScope.sicVpnConnected ? 1 : 0
          border.color: "#${c.base0D}"
          opacity: mainScope.sicVpnBusy ? 0.5 : 1.0

          RowLayout {
            id: sicVpnApplyRow
            anchors.centerIn: parent
            spacing: 6

            Text {
              text: "󰐊"
              color: mainScope.sicVpnConnected ? "#${c.base0D}" : "#${c.base05}"
              font.family: "${fontName}"
              font.pixelSize: 15
            }

            Text {
              text: "Apply"
              color: mainScope.sicVpnConnected ? "#${c.base0D}" : "#${c.base05}"
              font.family: "${fontName}"
              font.pixelSize: 12
              font.bold: true
            }
          }

          MouseArea {
            id: sicVpnApplyMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: !mainScope.sicVpnBusy
            cursorShape: Qt.PointingHandCursor
            onClicked: mainScope.toggleSicVpn()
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
              color: mainScope.sicVpnActiveTab === index ? "#${c.base02}" : "transparent"

              Text {
                anchors.centerIn: parent
                text: modelData
                color: mainScope.sicVpnActiveTab === index ? "#${c.base05}" : "#${c.base04}"
                font.family: "${fontName}"
                font.pixelSize: 12
                font.bold: mainScope.sicVpnActiveTab === index
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: mainScope.sicVpnActiveTab = index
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
        visible: mainScope.sicVpnActiveTab === 0

        // VPN Connection Card
        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: sicVpnCol.implicitHeight + 20
          radius: 12
          color: "#${c.base02}"
          border.width: mainScope.sicVpnConnected ? 1 : 0
          border.color: "#${c.base0D}"

          RowLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 10

            ColumnLayout {
              id: sicVpnCol
              Layout.fillWidth: true
              spacing: 3

              RowLayout {
                spacing: 6
                Rectangle {
                  width: 8
                  height: 8
                  radius: 4
                  color: mainScope.sicVpnConnected ? "#${c.base0D}" : "#${c.base04}"
                }
                Text {
                  text: "Work VPN"
                  color: "#${c.base05}"
                  font.family: "${fontName}"
                  font.pixelSize: 13
                  font.bold: true
                }
              }

              Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: mainScope.sicVpnConnected
                  ? (mainScope.sicVpnIp ? "Connected · " + mainScope.sicVpnIp : "Connected")
                  : "extranet.unileon.es · FNMT"
                color: "#${c.base04}"
                font.family: "${fontName}"
                font.pixelSize: 11
              }
            }

            Rectangle {
              Layout.preferredWidth: 74
              Layout.preferredHeight: 30
              radius: 9
              color: mainScope.sicVpnConnected ? "#33${c.base0D}" : (sicVpnBtnMouse.containsMouse ? "#${c.base03}" : "transparent")
              border.width: 1
              border.color: mainScope.sicVpnConnected ? "#${c.base0D}" : "#${c.base03}"
              opacity: mainScope.sicVpnBusy ? 0.5 : 1.0

              Text {
                anchors.centerIn: parent
                text: "Enable"
                color: mainScope.sicVpnConnected ? "#${c.base0D}" : "#${c.base05}"
                font.family: "${fontName}"
                font.pixelSize: 12
                font.bold: true
              }

              MouseArea {
                id: sicVpnBtnMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: !mainScope.sicVpnBusy
                cursorShape: Qt.PointingHandCursor
                onClicked: mainScope.toggleSicVpn()
              }
            }
          }
        }

        Item { Layout.fillHeight: true }

        Text {
          Layout.alignment: Qt.AlignHCenter
          text: mainScope.sicVpnBusy
            ? "Connecting..."
            : "Uses sudo openconnect with the FNMT certificate"
          color: mainScope.sicVpnBusy ? "#${c.base0A}" : "#${c.base04}"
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
        contentHeight: sicVpnConfigCol.implicitHeight + 6
        visible: mainScope.sicVpnActiveTab === 1
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
          id: sicVpnConfigCol
          width: parent.width
          spacing: 10

          // PKCS#12 Pass Phrase
          Text {
            text: "PKCS#12 Pass Phrase"
            color: "#${c.base05}"
            font.family: "${fontName}"
            font.pixelSize: 12
            font.bold: true
          }

          Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            radius: 8
            color: "#${c.base00}"
            border.width: 1
            border.color: sicVpnPkcsInput.activeFocus ? "#${c.base0D}" : "#${c.base03}"

            TextInput {
              id: sicVpnPkcsInput
              anchors.fill: parent
              anchors.margins: 6
              verticalAlignment: TextInput.AlignVCenter
              color: "#${c.base05}"
              font.family: "${fontName}"
              font.pixelSize: 12
              echoMode: TextInput.Password
              text: mainScope.sicVpnPkcs12Pass
              onAccepted: {
                mainScope.sicVpnPkcs12Pass = text;
                mainScope.setSicVpnConfig({ pkcs12Pass: text });
              }
            }
          }

          // Username
          Text {
            text: "Username"
            color: "#${c.base05}"
            font.family: "${fontName}"
            font.pixelSize: 12
            font.bold: true
          }

          Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            radius: 8
            color: "#${c.base00}"
            border.width: 1
            border.color: sicVpnUserInput.activeFocus ? "#${c.base0D}" : "#${c.base03}"

            TextInput {
              id: sicVpnUserInput
              anchors.fill: parent
              anchors.margins: 6
              verticalAlignment: TextInput.AlignVCenter
              color: "#${c.base05}"
              font.family: "${fontName}"
              font.pixelSize: 12
              text: mainScope.sicVpnUsername
              onAccepted: {
                mainScope.sicVpnUsername = text;
                mainScope.setSicVpnConfig({ username: text });
              }
            }
          }

          // Password
          Text {
            text: "Password"
            color: "#${c.base05}"
            font.family: "${fontName}"
            font.pixelSize: 12
            font.bold: true
          }

          Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            radius: 8
            color: "#${c.base00}"
            border.width: 1
            border.color: sicVpnPassInput.activeFocus ? "#${c.base0D}" : "#${c.base03}"

            TextInput {
              id: sicVpnPassInput
              anchors.fill: parent
              anchors.margins: 6
              verticalAlignment: TextInput.AlignVCenter
              color: "#${c.base05}"
              font.family: "${fontName}"
              font.pixelSize: 12
              echoMode: TextInput.Password
              text: mainScope.sicVpnPassword
              onAccepted: {
                mainScope.sicVpnPassword = text;
                mainScope.setSicVpnConfig({ password: text });
              }
            }
          }

          Item { Layout.fillHeight: true }

          // Save button
          Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: sicVpnSaveBtnLbl.implicitWidth + 24
            Layout.preferredHeight: 30
            radius: 9
            color: "#${c.base0D}"

            Text {
              id: sicVpnSaveBtnLbl
              anchors.centerIn: parent
              text: "Save"
              color: "#${c.base00}"
              font.family: "${fontName}"
              font.pixelSize: 12
              font.bold: true
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                mainScope.setSicVpnConfig({
                  pkcs12Pass: sicVpnPkcsInput.text,
                  username: sicVpnUserInput.text,
                  password: sicVpnPassInput.text
                });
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
      color: (root.activePopup === "sicVpn") ? "#E6${c.base02}" : "#CC${c.base01}"

      Text {
        anchors.centerIn: parent
        text: "󰃖"
        color: {
          if (mainScope.sicVpnBusy) return "#${c.base0A}";
          if (mainScope.sicVpnConnected) return "#${c.base0D}";
          return "#${c.base05}";
        }
        font.family: "${fontName}"
        font.pixelSize: 20
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.togglePopup("sicVpn", true)
      }
    }
  '';
}