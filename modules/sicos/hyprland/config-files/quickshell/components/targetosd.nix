{ config, lib, pkgs, c, fontName, ... }:
{
  # Shared per-screen feedback OSD (large bottom-center pill). Rendered once
  # per monitor inside the Variants block; shows up only on the output(s) that
  # are currently targeted by a multi-monitor setting (wallpaper output,
  # monitor scale, screen identify, ...) so the user knows which screen will be
  # affected. Size, position and styling intentionally mirror the Display
  # Manager's "Identify Screens" popup so every monitor-identification feedback
  # looks and behaves identically across widgets.
  widget = ''
    PanelWindow {
        id: targetOsdWindow
        screen: root.screen
        visible: mainScope.targetOsdOutputs.indexOf(root.screen.name) !== -1

        // Bottom-center anchoring (instead of the old top-center) matches the
        // Display Manager identify popup the user prefers: larger pill sitting
        // at the bottom edge of each targeted screen.
        anchors {
            top: false
            left: false
            right: false
            bottom: true
        }

        margins { bottom: 60 }

        color: "transparent"
        exclusiveZone: -1
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        implicitWidth: 340
        implicitHeight: 110

        Item {
            id: targetOsdContent
            anchors.fill: parent

            Behavior on opacity {
                NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
            }
            opacity: mainScope.targetOsdOutputs.indexOf(root.screen.name) !== -1 ? 1 : 0

            Rectangle {
                anchors.fill: parent
                color: "#E6${c.base01}"
                radius: 35
                border.color: "#66${c.base0D}"
                border.width: 2

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 18

                    Text {
                        text: "󰍹"
                        color: "#${c.base0D}"
                        font.family: "${fontName}"
                        font.pixelSize: 40
                        Layout.alignment: Qt.AlignVCenter
                    }

                    // The targeted screen name is the only text shown: it sits
                    // vertically centered against the icon for a clean, uniform
                    // look across every widget (wallpaper, control center and
                    // display-manager identify all render the same pill).
                    Text {
                        // Empty value falls back to the name of the screen the
                        // OSD is rendered on (used to identify each monitor)
                        text: mainScope.targetOsdValue !== "" ? mainScope.targetOsdValue : root.screen.name
                        color: "#${c.base05}"
                        font.family: "${fontName}"
                        font.pixelSize: 32
                        font.bold: true
                        Layout.alignment: Qt.AlignVCenter
                    }
                }
            }
        }
    }
  '';
}
