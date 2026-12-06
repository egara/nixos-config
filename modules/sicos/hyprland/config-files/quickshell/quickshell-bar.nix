{ config, lib, nixosConfig, pkgs }:

let
  c = config.lib.stylix.colors;
  fontName = config.stylix.fonts.monospace.name;
  barCfg = nixosConfig.programs.sicos.hyprland.bar;
  
  # Import modularized components
  battery = import ./components/battery.nix { inherit config lib pkgs c fontName; };
  wallpaper = import ./components/wallpaper.nix { inherit config lib pkgs c fontName; };
  workspaces = import ./components/workspaces.nix { inherit config lib pkgs c fontName; };
  clock = import ./components/clock.nix { inherit config lib pkgs c fontName; };
  system = import ./components/system.nix { inherit config lib pkgs c fontName; };
  sysinfo = import ./components/sysinfo.nix { inherit config lib pkgs c fontName; };
  misc = import ./components/misc.nix { inherit config lib pkgs c fontName; };
  controlcenter = import ./components/controlcenter.nix { inherit config lib pkgs c fontName; };
  tray = import ./components/tray.nix { inherit config lib pkgs c fontName; };
  progressOsd = import ./components/progressOsd.nix { inherit config lib pkgs c fontName; };
  overview = import ./components/overview.nix { inherit config lib pkgs c fontName; };
  windowSwitcher = import ./components/windowswitcher.nix { inherit config lib pkgs c fontName; };
  windowKiller = import ./components/windowkiller.nix { inherit config lib pkgs c fontName; };
  monitorManager = import ./components/monitormanager.nix { inherit config lib pkgs c fontName; };
  targetOsd = import ./components/targetosd.nix { inherit config lib pkgs c fontName; };

  # Normalize string-only or attrset widget definitions into a uniform shape
  normalizeWidget = name: val:
    let
      qmlId = lib.replaceStrings [ "-" "." " " ] [ "_" "_" "_" ] name;
      base =
        if builtins.isString val then
          { widget = val; popup = ""; popupContent = ""; popupWidth = 260; popupHeight = 160; openOnHover = true; needsKeyboard = false; scope = ""; imports = []; }
        else
          {
            widget = val.widget or "";
            popup = val.popup or "";
            popupContent = val.popupContent or "";
            popupWidth = val.popupWidth or 260;
            popupHeight = val.popupHeight or 160;
            openOnHover = val.openOnHover or true;
            needsKeyboard = val.needsKeyboard or false;
            scope = val.scope or "";
            imports = val.imports or [];
          };
      hasManagedPopup = base.popup == "" && base.popupContent != "";
      wrappedWidget =
        if !hasManagedPopup then base.widget
        else ''
          RowLayout {
              id: managedWrapper_${qmlId}
              spacing: 0
              Layout.alignment: Qt.AlignVCenter

              ${base.widget}

              HoverHandler {
                  onHoveredChanged: {
                      if (hovered) {
                          root.setHoverState("_hoveredWidgets", "${name}", true);
                          managedCloseTimer_${qmlId}.stop();
                          ${lib.optionalString base.openOnHover "managedOpenTimer_${qmlId}.start();"}
                      } else {
                          root.setHoverState("_hoveredWidgets", "${name}", false);
                          ${lib.optionalString base.openOnHover "managedOpenTimer_${qmlId}.stop();"}
                          managedCloseTimer_${qmlId}.start();
                      }
                  }
              }

              ${lib.optionalString base.openOnHover ''
              Timer {
                  id: managedOpenTimer_${qmlId}
                  interval: 200
                  repeat: false
                  onTriggered: root.openPopup("${name}", ${if base.needsKeyboard then "true" else "false"})
              }
              ''}

              Timer {
                  id: managedCloseTimer_${qmlId}
                  interval: 400
                  repeat: false
                  onTriggered: if (!root.isManagedHovering("${name}")) root.closePopup("${name}")
              }
          }
        '';
      managedPopup =
        if !hasManagedPopup then base.popup
        else ''
          PopupWindow {
              id: managedPopup_${qmlId}
              anchor.item: managedWrapper_${qmlId}
              anchor.edges: Edges.Bottom
              anchor.gravity: Edges.Bottom
              visible: root.activePopup === "${name}" || managedPopupContent_${qmlId}.opacity > 0
              implicitWidth: ${toString base.popupWidth}
              implicitHeight: ${toString base.popupHeight}
              color: "transparent"

              HyprlandFocusGrab {
                  active: root.activePopup === "${name}"
                  windows: [managedPopup_${qmlId}, root]
                  onCleared: root.closePopup("${name}")
              }

              Item {
                  id: managedPopupContent_${qmlId}
                  width: parent.width
                  height: parent.height
                  opacity: root.activePopup === "${name}" ? 1 : 0
                  y: root.activePopup === "${name}" ? 0 : -20

                  Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                  Behavior on y { NumberAnimation { duration: 250; easing.type: Easing.OutBack } }

                  Rectangle {
                      anchors.fill: parent
                      anchors.topMargin: 10
                      radius: 16
                      color: "#F0${c.base01}"
                      border.color: "#${c.base02}"
                      border.width: 1

                      ${base.popupContent}
                  }

                  HoverHandler {
                      onHoveredChanged: {
                          if (hovered) {
                              root.setHoverState("_hoveredPopups", "${name}", true);
                              managedPopupCloseTimer_${qmlId}.stop();
                          } else {
                              root.setHoverState("_hoveredPopups", "${name}", false);
                              managedPopupCloseTimer_${qmlId}.start();
                          }
                      }
                  }

                  Timer {
                      id: managedPopupCloseTimer_${qmlId}
                      interval: 400
                      repeat: false
                      onTriggered: if (!root.isManagedHovering("${name}")) root.closePopup("${name}")
                  }
              }
          }
        '';
    in
      base // {
        widget = wrappedWidget;
        popup = managedPopup;
      };

  builtinWidgets = {
    system = normalizeWidget "system" system;
    sysinfo = normalizeWidget "sysinfo" sysinfo;
    workspaces = normalizeWidget "workspaces" workspaces;
    clock = normalizeWidget "clock" clock;
    tray = normalizeWidget "tray" tray;
    wallpaper = normalizeWidget "wallpaper" wallpaper;
    battery = normalizeWidget "battery" battery;
    misc = normalizeWidget "misc" misc;
    controlcenter = normalizeWidget "controlcenter" controlcenter;
  };

  resolveCustomWidget = name: w:
    let
      raw =
        if w.module != null then
          let
            loaded = if builtins.isPath w.module then import w.module else w.module;
          in
            loaded { inherit config lib pkgs c fontName; }
        else
          {
            inherit (w) widget popup popupContent popupWidth popupHeight openOnHover needsKeyboard scope imports;
          };
    in
      normalizeWidget name raw;

  customWidgets = lib.mapAttrs resolveCustomWidget barCfg.widgets;
  allWidgets = builtinWidgets // customWidgets;

  resolveWidget = name:
    if builtins.hasAttr name allWidgets then
      allWidgets.${name}
    else
      builtins.throw "SicOS-Bar: unknown widget '${name}'. Define it under programs.sicos.hyprland.bar.widgets or use a built-in widget (${lib.concatStringsSep ", " (builtins.attrNames builtinWidgets)}).";

  leftNames = barCfg.left ++ barCfg.extraLeft;
  centerNames = barCfg.center ++ barCfg.extraCenter;
  rightNames = barCfg.right ++ barCfg.extraRight;
  activeNames = lib.unique (leftNames ++ centerNames ++ rightNames);
  activeWidgets = map resolveWidget activeNames;

  leftWidgetsCode = lib.concatMapStringsSep "\n" (name: (resolveWidget name).widget) leftNames;
  centerWidgetsCode = lib.concatMapStringsSep "\n" (name: (resolveWidget name).widget) centerNames;
  rightWidgetsCode = lib.concatMapStringsSep "\n" (name: (resolveWidget name).widget) rightNames;
  popupsCode = lib.concatMapStringsSep "\n" (w: w.popup) activeWidgets;
  scopesCode = lib.concatMapStringsSep "\n" (w: w.scope) activeWidgets;
  extraImportsCode = lib.concatStringsSep "\n" (lib.unique (lib.concatMap (w: w.imports) activeWidgets));
in
''
//@ pragma UseQApplication
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import Quickshell.Services.UPower
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.Notifications
import Quickshell.Io // for Process
import Qt5Compat.GraphicalEffects
import "Model.js" as Model
${extraImportsCode}

Scope {
    id: mainScope
    property bool overviewActive: false
    property string overviewTargetScreen: ""
    property bool windowSwitcherActive: false
    property string windowSwitcherTargetScreen: ""
    // Monotonic counter used as an event signal for the per-screen switcher
    // instances: incrementing it notifies every instance through the
    // change handler, and only the target screen acts on it.
    property int windowSwitcherCycleRequest: 0
    property bool windowKillerActive: false
    property string windowKillerTargetScreen: ""
    property bool monitorManagerActive: false
    property string monitorManagerTargetScreen: ""

    // Progress OSD State (global across screens)
    property int progressOsdValue: 0
    property string progressOsdType: ""
    property string progressOsdText: ""
    property bool progressOsdVisible: false
    property bool dndMode: false

    Timer {
        id: progressOsdTimer
        interval: 2000
        repeat: false
        onTriggered: mainScope.progressOsdVisible = false
    }

    // Target OSD state: list of output names that should show the shared
    // feedback OSD so the user knows which screen a setting will affect
    // (wallpaper output, monitor scale, ...)
    property var targetOsdOutputs: []
    property string targetOsdLabel: "Output"
    property string targetOsdValue: ""

    Timer {
        id: targetOsdTimer
        interval: 2000
        repeat: false
        onTriggered: mainScope.targetOsdOutputs = []
    }

    function showTargetOsd(outputs, label, value) {
        mainScope.targetOsdOutputs = outputs;
        mainScope.targetOsdLabel = (label !== undefined && label !== "") ? label : "Output";
        mainScope.targetOsdValue = (value !== undefined) ? value : "";
        targetOsdTimer.restart();
    }

    // Monitor identification OSD state: flashes every connected screen with
    // its own connector name so physical displays can be matched to the UI
    property bool monitorIdentifyActive: false

    Timer {
        id: monitorIdentifyTimer
        interval: 3000
        repeat: false
        onTriggered: mainScope.monitorIdentifyActive = false
    }

    function showMonitorIdentify() {
        mainScope.monitorIdentifyActive = true;
        monitorIdentifyTimer.restart();
    }

    // Notifications Model and Server (global across screens)
    property var notifObjects: ({})
    property var expandedGroups: ({})
    
    function toggleGroup(appName) {
        var copy = Object.assign({}, expandedGroups);
        if (copy[appName]) {
            delete copy[appName];
        } else {
            copy[appName] = true;
        }
        expandedGroups = copy;
    }
    
    ListModel {
        id: notificationModel
    }

    NotificationServer {
        id: notifServer
        
        keepOnReload: false
        actionsSupported: true
        actionIconsSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        bodyMarkupSupported: true
        imageSupported: true
        inlineReplySupported: true
        persistenceSupported: true

        onNotification: notif => {
            if (notif.summary === "Volume" || notif.summary === "Brightness") {
                var val = 0;
                if (notif.hints && notif.hints["value"] !== undefined) {
                    val = notif.hints["value"];
                }
                
                var isMuted = notif.body && notif.body.toString().toLowerCase().indexOf("muted") !== -1;
                if (isMuted) val = 0;
                
                mainScope.progressOsdType = notif.summary;
                mainScope.progressOsdValue = val;
                mainScope.progressOsdVisible = true;
                progressOsdTimer.restart();
                
                try { notif.dismiss(); } catch(e) {}
                return;
            }

            if (notif.summary === "Caffeine" || notif.summary === "Night Mode") {
                var isEnabled = notif.body && notif.body.toString().toLowerCase().indexOf("enabled") !== -1;
                mainScope.progressOsdType = notif.summary;
                mainScope.progressOsdValue = isEnabled ? 1 : 0;
                mainScope.progressOsdVisible = true;
                progressOsdTimer.restart();

                try { notif.dismiss(); } catch(e) {}
                return;
            }

            if (notif.summary === "Power Profile" || notif.summary === "Energy Profile") {
                var b = notif.body ? notif.body.toString().toLowerCase() : "";
                var profVal = 1;
                var profText = "Balanced";
                if (b.indexOf("saver") !== -1 || b.indexOf("power-saver") !== -1) {
                    profVal = 0;
                    profText = "Power Saver";
                } else if (b.indexOf("performance") !== -1) {
                    profVal = 2;
                    profText = "Performance";
                }
                mainScope.progressOsdType = "Power Profile";
                mainScope.progressOsdValue = profVal;
                mainScope.progressOsdText = profText;
                mainScope.progressOsdVisible = true;
                progressOsdTimer.restart();

                try { notif.dismiss(); } catch(e) {}
                return;
            }

            notif.tracked = true;
            
            var iconName = notif.image;
            if (!iconName || iconName === "") {
                iconName = notif.appIcon;
            }
            if (!iconName || iconName === "") {
                iconName = notif.desktopEntry;
            }
            if (!iconName || iconName === "") {
                iconName = "dialog-information"; // fallback
            }
            
            var safeBody = notif.body ? notif.body.toString().replace(/<[^>]*>?/gm, "") : "";
            
            mainScope.notifObjects[notif.id] = notif;
            
            // Listen for when the sender closes the notification
            if (notif.Retainable) {
                var dropHandler = function() {
                    mainScope.forceDismissNotification(notif.id, true);
                };
                notif.Retainable.dropped.connect(dropHandler);
            }
            
            // Extract existing data for the same app to keep them grouped
            var appNameToMatch = notif.appName || "Sistema";
            var existingData = [];
            for (var i = notificationModel.count - 1; i >= 0; i--) {
                var item = notificationModel.get(i);
                if (item.appName === appNameToMatch) {
                    if (item.notifId !== notif.id) {
                        existingData.unshift({
                            notifId: item.notifId,
                            appName: item.appName,
                            summary: item.summary,
                            body: item.body,
                            iconName: item.iconName,
                            desktopEntry: item.desktopEntry || "",
                            appIcon: item.appIcon || "",
                            timeStr: item.timeStr
                        });
                    }
                    notificationModel.remove(i);
                }
            }
            
            notificationModel.insert(0, {
                notifId: notif.id,
                appName: appNameToMatch,
                summary: notif.summary || "",
                body: safeBody,
                iconName: iconName,
                desktopEntry: notif.desktopEntry || "",
                appIcon: notif.appIcon || "",
                timeStr: Qt.formatTime(new Date(), "hh:mm")
            });
            
            for (var j = 0; j < existingData.length; j++) {
                notificationModel.insert(j + 1, existingData[j]);
            }
            
            if (!mainScope.dndMode) {
                // Play notification sound
                soundPlayer.running = true;
                
                // Show OSD popup
                var osdId = notif.id;
                mainScope.removeOsd(osdId); // Clear existing if this is an update
                
                osdModel.insert(0, {
                    notifId: osdId,
                    appName: notif.appName || "Sistema",
                    summary: notif.summary || "",
                    body: safeBody,
                    iconName: iconName,
                    desktopEntry: notif.desktopEntry || "",
                    appIcon: notif.appIcon || "",
                    timeStr: Qt.formatTime(new Date(), "hh:mm")
                });
                
                // Auto-dismiss OSD after 5 seconds
                var timerCode = 'import QtQuick; Timer { interval: 5000; running: true; repeat: false; onTriggered: { mainScope.removeOsd(' + osdId + '); this.destroy(); } }';
                Qt.createQmlObject(timerCode, mainScope, "osdTimer" + osdId);
            }
        }
    }
    
    property var removalQueue: []
    Timer {
        id: removalTimer
        interval: 120
        repeat: true
        onTriggered: {
            if (mainScope.removalQueue.length > 0) {
                var notifId = mainScope.removalQueue.shift();
                mainScope.forceDismissNotification(notifId);
            } else {
                stop();
            }
        }
    }
    
    function clearNotifications() {
        var newQueue = mainScope.removalQueue.slice();
        var toQueue = [];
        var toInstant = [];
        var seenApps = {};
        
        for (var i = 0; i < notificationModel.count; i++) {
            var notif = notificationModel.get(i);
            var isExpanded = mainScope.expandedGroups[notif.appName] === true;
            
            if (isExpanded || !seenApps[notif.appName]) {
                toQueue.push(notif.notifId);
                seenApps[notif.appName] = true;
            } else {
                toInstant.push(notif.notifId);
            }
        }
        
        for (var j = 0; j < toInstant.length; j++) {
            mainScope.forceDismissNotification(toInstant[j]);
        }
        for (var k = 0; k < toQueue.length; k++) {
            newQueue.push(toQueue[k]);
        }
        
        mainScope.removalQueue = newQueue;
        if (mainScope.removalQueue.length > 0) removalTimer.start();
    }
    
    function dismissNotificationGroup(appName) {
        var newQueue = mainScope.removalQueue.slice();
        var isExpanded = mainScope.expandedGroups[appName] === true;
        var firstFound = false;
        var toQueue = [];
        var toInstant = [];
        
        for (var i = 0; i < notificationModel.count; i++) {
            var notif = notificationModel.get(i);
            if (notif.appName === appName) {
                if (isExpanded || !firstFound) {
                    toQueue.push(notif.notifId);
                    firstFound = true;
                } else {
                    toInstant.push(notif.notifId);
                }
            }
        }
        
        for (var j = 0; j < toInstant.length; j++) {
            mainScope.forceDismissNotification(toInstant[j]);
        }
        for (var k = 0; k < toQueue.length; k++) {
            newQueue.push(toQueue[k]);
        }
        
        mainScope.removalQueue = newQueue;
        if (mainScope.removalQueue.length > 0) removalTimer.start();
    }
    
    function removeOsd(id) {
        for (var i = 0; i < osdModel.count; i++) {
            if (osdModel.get(i).notifId === id) {
                osdModel.remove(i);
                break;
            }
        }
    }
    
    function forceDismissNotification(notifId, fromSender) {
        removeOsd(notifId);
        for (var i = 0; i < notificationModel.count; i++) {
            if (notificationModel.get(i).notifId === notifId) {
                var obj = mainScope.notifObjects[notifId];
                delete mainScope.notifObjects[notifId];
                notificationModel.remove(i);
                if (!fromSender && obj) {
                    try { obj.dismiss(); } catch(e) {}
                }
                break;
            }
        }
    }
    
    function invokeDefaultAction(notifId) {
        var obj = mainScope.notifObjects[notifId];
        if (obj) {
            var invoked = false;
            if (typeof obj.invokeDefaultAction === 'function') {
                try { obj.invokeDefaultAction(); invoked = true; } catch(e) {}
            } else if (obj.actions) {
                for (var i = 0; i < obj.actions.length; i++) {
                    if (obj.actions[i].id === "default") {
                        try { obj.actions[i].invoke(); invoked = true; } catch(e) {}
                        break;
                    }
                }
                if (!invoked && obj.actions.length > 0) {
                    try { obj.actions[0].invoke(); invoked = true; } catch(e) {}
                }
            }
            mainScope.forceDismissNotification(notifId, false);
        }
    }

    // Storage for OSD notifications
    ListModel { id: osdModel }
    
    // Sound player
    Process {
        id: soundPlayer
        command: ["pw-play", "/run/current-system/sw/share/sounds/freedesktop/stereo/message.oga"]
    }

    // Helper component to run commands
    Process {
        id: cmdRunner
    }

Variants {
    model: Quickshell.screens

PanelWindow {
    id: root
    required property var modelData
    screen: modelData
    
    // Floating bar setup
    anchors {
        top: true
        left: true
        right: true
    }
    
    WlrLayershell.keyboardFocus: root.activePopupNeedsKeyboard ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "sicos:bar"
    
    // Add some margins for a floating look
    margins {
        top: 2
        left: 12
        right: 12
    }
    
    implicitHeight: 40
    color: "transparent"
    
    // Exclusive zone so windows don't overlap
    exclusiveZone: 40

    // Unified popup state: at most one bar popup open at a time.
    // Built-in and custom widgets use openPopup/closePopup/togglePopup.
    property string activePopup: ""
    property bool activePopupNeedsKeyboard: false
    property real activePopupAnchorX: 0

    function openPopup(id, needsKeyboard) {
        root.activePopup = id;
        root.activePopupNeedsKeyboard = (needsKeyboard === true);
    }

    function closePopup(id) {
        if (root.activePopup === id) {
            root.closePopups();
        }
    }

    function closePopups() {
        root.activePopup = "";
        root.activePopupNeedsKeyboard = false;
    }

    function togglePopup(id, needsKeyboard) {
        if (root.activePopup === id) {
            root.closePopups();
        } else {
            root.openPopup(id, needsKeyboard);
        }
    }

    // Shared hover state for managed third-party popups
    property var _hoveredWidgets: ({})
    property var _hoveredPopups: ({})

    function setHoverState(mapName, id, state) {
        let next = Object.assign({}, root[mapName]);
        next[id] = state;
        root[mapName] = next;
    }

    function isManagedHovering(id) {
        return Boolean(root._hoveredWidgets[id]) || Boolean(root._hoveredPopups[id]);
    }

    // Per-widget hover and anchor state for built-in popups
    property bool batteryHovering: false
    property real wallpaperButtonX: 0
    property bool wallpaperHovering: false
    property bool sysinfoHovering: false
    property bool clockHovering: false
    property real miscButtonX: 0
    property bool miscHovering: false
    property real controlcenterButtonX: 0
    property bool controlcenterHovering: false
    
    // Invisible background window to catch outside clicks
    PanelWindow {
        id: backgroundCatcher
        screen: root.screen
        anchors {
            top: true; bottom: true; left: true; right: true
        }
        color: "#01000000"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusiveZone: -1
        visible: root.activePopup !== ""
        
        MouseArea {
            anchors.fill: parent
            onClicked: root.closePopups()
        }
    }

    // --- POPUPS ---
    ${popupsCode}

    // Per-screen OSD giving feedback about the wallpaper target output
    ${targetOsd.widget}

    Rectangle {
        anchors.fill: parent
        color: "#99${c.base00}" // Stylix background with some transparency (99 = 60%)
        radius: 12
        border.color: "#${c.base02}"
        border.width: 1

        // ==========================================
        // LEFT WIDGETS
        // ==========================================
        RowLayout {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 4
            spacing: 10

            ${leftWidgetsCode}
        }

        // ==========================================
        // CENTER WIDGETS
        // ==========================================
        RowLayout {
            anchors.centerIn: parent
            
            ${centerWidgetsCode}
        }

        // ==========================================
        // RIGHT WIDGETS
        // ==========================================
        RowLayout {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.rightMargin: 4
            spacing: 10

            ${rightWidgetsCode}
        }
    }
}
}

    // --- OSD WINDOW ---
    PanelWindow {
        id: osdWindow
        visible: osdModel.count > 0
        
        anchors {
            top: true
            left: false
            right: false
            bottom: false
        }
        
        margins { top: 60 }
        
        color: "transparent"
        exclusiveZone: -1
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        
        implicitWidth: 440
        implicitHeight: osdList.height
        
        ListView {
            id: osdList
            width: 440
            height: Math.min(contentHeight, 700)
            spacing: 6
            interactive: false
            
            add: Transition {
                ParallelAnimation {
                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 300; easing.type: Easing.OutCubic }
                    NumberAnimation { property: "y"; from: -20; duration: 300; easing.type: Easing.OutBack }
                }
            }
            remove: Transition {
                NumberAnimation { property: "opacity"; to: 0; duration: 200; easing.type: Easing.OutCubic }
            }
            
            model: osdModel
            delegate: Rectangle {
                    id: osdRect
                    property bool expanded: false
                    width: 440
                    implicitHeight: Math.max(78, osdCol.implicitHeight + 24)
                    color: "#F0${c.base01}"
                    radius: 14
                    border.color: "#33${c.base05}"
                    border.width: 1
                    clip: true
                    
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            mainScope.invokeDefaultAction(model.notifId);
                        }
                    }

                    Rectangle {
                        id: osdIcon
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.margins: 10
                        width: 56
                        radius: 8
                        color: "transparent"
                        clip: true

                        Image {
                            anchors.fill: parent
                            source: {
                                var img = model.iconName.toString();
                                if (img.startsWith("image://") || img.startsWith("file://")) return img;
                                if (img.startsWith("/")) return "file://" + img;
                                return "image://icon/" + img;
                            }
                            sourceSize.width: 128
                            sourceSize.height: 128
                            fillMode: Image.PreserveAspectFit
                            
                            onStatusChanged: {
                                if (status === Image.Error) {
                                    if (model.desktopEntry && source.toString() !== "image://icon/" + model.desktopEntry) {
                                        source = "image://icon/" + model.desktopEntry;
                                    } else if (model.appIcon && source.toString() !== "image://icon/" + model.appIcon) {
                                        source = "image://icon/" + model.appIcon;
                                    } else {
                                        var generic = "image://icon/dialog-information";
                                        if (source.toString() !== generic) source = generic;
                                    }
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        id: osdCol
                        anchors.left: osdIcon.right
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.margins: 12
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: model.appName
                                color: "#${c.base0D}"
                                font.family: "${fontName}"
                                font.pixelSize: 15
                                font.bold: true
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                            Text {
                                text: model.timeStr
                                color: "#${c.base04}"
                                font.family: "${fontName}"
                                font.pixelSize: 13
                            }
                            
                            // Expand button
                            Rectangle {
                                Layout.preferredWidth: 22
                                Layout.preferredHeight: 22
                                radius: 6
                                color: osdExpandArea.containsMouse ? "#33${c.base0D}" : "#1A${c.base0D}"
                                border.color: osdExpandArea.containsMouse ? "#66${c.base0D}" : "#33${c.base0D}"
                                border.width: 1
                                visible: bodyText.truncated || osdRect.expanded
                                
                                Text {
                                    anchors.centerIn: parent
                                    text: osdRect.expanded ? "󰅃" : "󰅀"
                                    color: "#${c.base0D}"
                                    font.family: "${fontName}"
                                    font.pixelSize: 15
                                }
                                
                                MouseArea {
                                    id: osdExpandArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (mouse) => {
                                        mouse.accepted = true;
                                        osdRect.expanded = !osdRect.expanded;
                                    }
                                }
                            }
                            
                            // Close button
                            Rectangle {
                                Layout.preferredWidth: 22
                                Layout.preferredHeight: 22
                                radius: 6
                                color: osdCloseArea.containsMouse ? "#33${c.base08}" : "#1A${c.base08}"
                                border.color: osdCloseArea.containsMouse ? "#66${c.base08}" : "#33${c.base08}"
                                border.width: 1
                                
                                Text {
                                    anchors.centerIn: parent
                                    text: "󰅖"
                                    color: "#${c.base08}"
                                    font.family: "${fontName}"
                                    font.pixelSize: 15
                                }
                                
                                MouseArea {
                                    id: osdCloseArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: (mouse) => {
                                        mouse.accepted = true;
                                        mainScope.forceDismissNotification(model.notifId, false);
                                    }
                                }
                            }
                        }

                        Text {
                            text: model.summary
                            color: "#${c.base05}"
                            font.family: "${fontName}"
                            font.pixelSize: 16
                            font.bold: true
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }

                        Text {
                            id: bodyText
                            text: model.body
                            color: "#${c.base04}"
                            font.family: "${fontName}"
                            font.pixelSize: 14
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            maximumLineCount: osdRect.expanded ? 100 : 2
                            elide: Text.ElideRight
                            visible: text !== ""
                        }
                    }    
                }
            }
        }
    
    ${progressOsd.widget}
    
    // FIFO listener for Hyprland -> Quickshell window switcher toggle
    Process {
        id: switcherFifo
        command: ["bash", "-c", "FIFO=/tmp/sicos-switcher-fifo; rm -f $FIFO; mkfifo $FIFO; tail -f $FIFO"]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
                var msg = line.trim();
                if (msg.startsWith("toggle")) {
                    var count = 0;
                    if (typeof Hyprland !== "undefined" && Hyprland.toplevels) {
                        var toplevels = Array.from(Hyprland.toplevels.values);
                        for (var i = 0; i < toplevels.length; i++) {
                            var w = toplevels[i];
                            if (w && w.workspace && !w.workspace.name.startsWith("special:")) {
                                count++;
                            }
                        }
                    }
                    if (count > 0) {
                        if (windowSwitcherActive) {
                            // A repeated Alt+Tab while the overlay is open
                            // cycles the selection instead of closing it
                            // (classic Alt+Tab behavior).
                            windowSwitcherCycleRequest++;
                        } else {
                            // Target the focused monitor passed by toggle-switcher.sh;
                            // an empty target falls back to rendering on every screen.
                            var parts = msg.split(/\s+/);
                            windowSwitcherTargetScreen = parts.length > 1 ? parts[1] : "";
                            windowSwitcherActive = true;
                        }
                    } else {
                        windowSwitcherActive = false;
                    }
                }
            }
        }
    }

    // FIFO listener for Hyprland -> Quickshell monitor manager toggle
    Process {
        id: monitorManagerFifo
        command: ["bash", "-c", "FIFO=/tmp/sicos-monitors-fifo; rm -f $FIFO; mkfifo $FIFO; tail -f $FIFO"]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
                var msg = line.trim();
                if (msg.startsWith("toggle")) {
                    if (monitorManagerActive) {
                        monitorManagerActive = false;
                    } else {
                        // Target the focused monitor passed by toggle-monitormanager.sh;
                        // an empty target falls back to rendering on every screen.
                        var parts = msg.split(/\s+/);
                        monitorManagerTargetScreen = parts.length > 1 ? parts[1] : "";
                        monitorManagerActive = true;
                    }
                }
            }
        }
    }

    // FIFO listener for Hyprland -> Quickshell workspace overview toggle
    Process {
        id: overviewFifo
        command: ["bash", "-c", "FIFO=/tmp/sicos-overview-fifo; rm -f $FIFO; mkfifo $FIFO; tail -f $FIFO"]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
                var msg = line.trim();
                var parts = msg.split(/\s+/);
                var action = parts[0];
                var target = parts.length > 1 ? parts[1] : "";

                if (action === "open") {
                    overviewTargetScreen = target;
                    overviewActive = true;
                } else if (action === "close") {
                    overviewActive = false;
                } else if (action === "toggle") {
                    if (overviewActive) {
                        overviewActive = false;
                    } else {
                        overviewTargetScreen = target;
                        overviewActive = true;
                    }
                }
            }
        }
    }

    ${overview}
    ${windowSwitcher}
    ${windowKiller}
    ${monitorManager}
    ${scopesCode}
}
''
