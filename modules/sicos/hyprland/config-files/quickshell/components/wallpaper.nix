{ config, lib, pkgs, c, fontName }:
let
  # Resolve the backend script path per-user at build time so the module
  # works on any machine regardless of the username (never hardcode /home/<user>)
  sicosWallpapersPy = "${config.home.homeDirectory}/.config/sicos/scripts/sicos-wallpapers.py";
in
{
  popup = ''
    PopupWindow {
        id: wallpaperPopup
        anchor.window: root
        anchor.rect.x: root.width - 10
        anchor.rect.y: root.height
        anchor.rect.width: 1
        anchor.rect.height: 1
        anchor.edges: Edges.Bottom | Edges.Right
        visible: root.activePopup === "wallpaper" || popupContentWallpaper.opacity > 0
        implicitWidth: 640
        implicitHeight: 700
        color: "transparent"

        HyprlandFocusGrab {
            active: root.activePopup === "wallpaper"
            windows: [wallpaperPopup, root]
            onCleared: root.closePopup("wallpaper")
        }

        Item {
            id: popupContentWallpaper
            width: parent.width
            height: parent.height

            opacity: root.activePopup === "wallpaper" ? 1 : 0
            y: root.activePopup === "wallpaper" ? 0 : -20

            Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: 250; easing.type: Easing.OutBack } }

            // State & Data properties
            property var allItems: []
            property var folderList: ["All"]
            property string activeFolder: "All"
            property string currentWallpaperPath: ""
            property string wallpapersDirPath: "${config.home.homeDirectory}/.config/sicos/wallpapers"
            property string searchText: ""
            property bool isScanning: false

            // Wallpaper deletion state (gallery trash button)
            // deletePendingPath holds the wallpaper awaiting confirmation; a
            // second click on the same trash button deletes it (destructive action guard)
            property string deletePendingPath: ""
            property string deleteTargetPath: ""
            // Paths of cards currently fading out after a confirmed deletion.
            // The delegate fades/scales these to 0 (see cardDelegate) before
            // applyDeletion drops their rows, so removal reads as a soft
            // fade-out followed by a gentle reflow of the remaining cards.
            property var deletingPaths: []

            // Multi-monitor & Resize mode settings
            property var outputList: ["All Outputs"]
            property string selectedOutput: "All Outputs"
            property var outputWallpapers: ({})
            property string selectedResize: "stretch"
            property var resizeOptions: ["fit", "crop", "stretch", "no"]
            property int openDropdownIndex: -1 // -1: closed, 1: outputs dropdown, 2: resize dropdown

            // Grid model: a ListModel (instead of a plain JS array) lets the
            // gallery drop a single row after a deletion, so the view can
            // animate the remaining cards into place instead of rebuilding
            // every delegate (which reloads thumbnails and loses scroll/focus)
            ListModel {
                id: galleryModel
            }

            function filterItems() {
                // Rebuild the grid model from the master list. A full rebuild
                // is fine for search/folder changes; deletions use the
                // surgical applyDeletion() path so the grid reflows smoothly.
                galleryModel.clear();
                var q = searchText.trim().toLowerCase();
                for (var i = 0; i < allItems.length; i++) {
                    var it = allItems[i];
                    if (activeFolder !== "All" && it.folder !== activeFolder) continue;
                    if (q !== "" && it.name.toLowerCase().indexOf(q) === -1) continue;
                    galleryModel.append(it);
                }
            }

            function setWallpaper(filePath) {
                currentWallpaperPath = filePath;
                if (selectedOutput !== "All Outputs") {
                    outputWallpapers[selectedOutput] = filePath;
                } else {
                    for (var i = 0; i < outputList.length; i++) {
                        var outName = outputList[i];
                        if (outName !== "All Outputs") {
                            outputWallpapers[outName] = filePath;
                        }
                    }
                }
                var targetOut = selectedOutput === "All Outputs" ? "all" : selectedOutput;
                wallpaperSetProc.command = ["python3", "${sicosWallpapersPy}", "--set", filePath, "-o", targetOut, "-r", selectedResize];
                wallpaperSetProc.running = true;
            }

            function setRandom() {
                var targetOut = selectedOutput === "All Outputs" ? "all" : selectedOutput;
                wallpaperRandomProc.command = ["python3", "${sicosWallpapersPy}", "--random", "-o", targetOut, "-r", selectedResize];
                wallpaperRandomProc.running = true;
            }

            function refreshList() {
                isScanning = true;
                wallpaperListProc.running = true;
            }

            // Apply a completed deletion in place. The affected cards have
            // already faded out via deletingPaths, so this just drops the
            // removed entries from the master list and removes their rows from
            // the grid model; the view's removeDisplaced transition then slides
            // the remaining cards into the freed space - no full rescan, no
            // lost scroll position or focus. deletedPaths may hold more than
            // one entry because deleting a symlink also removes its target.
            function applyDeletion(deletedPaths) {
                var newAll = [];
                for (var i = 0; i < allItems.length; i++) {
                    if (deletedPaths.indexOf(allItems[i].path) === -1) newAll.push(allItems[i]);
                }
                allItems = newAll;

                // Collect matching row indices first, then remove them from
                // highest to lowest so the remaining indices stay valid
                var removeIdx = [];
                for (var j = 0; j < galleryModel.count; j++) {
                    if (deletedPaths.indexOf(galleryModel.get(j).path) !== -1) removeIdx.push(j);
                }
                for (var k = removeIdx.length - 1; k >= 0; k--) {
                    galleryModel.remove(removeIdx[k]);
                }

                // Drop stale references when the deleted wallpaper was active
                if (deletedPaths.indexOf(currentWallpaperPath) !== -1) {
                    currentWallpaperPath = "";
                }
                var newOutputs = {};
                for (var o in outputWallpapers) {
                    if (deletedPaths.indexOf(outputWallpapers[o]) === -1) {
                        newOutputs[o] = outputWallpapers[o];
                    }
                }
                outputWallpapers = newOutputs;

                deletePendingPath = "";
                deleteTargetPath = "";
            }

            // Request deletion of a wallpaper: the first click only arms the
            // confirmation (red trash + checkmark); only a second click on the
            // check icon deletes it. Clicking the check of another card cancels
            // the pending state instead of arming a new one.
            function requestDeleteWallpaper(filePath) {
                // Ignore clicks on a card that is already fading out (its
                // deletion is in flight), so a stray click can't re-arm or
                // re-trigger a delete that has already been committed
                if (deletingPaths.indexOf(filePath) !== -1) return;
                if (deletePendingPath === filePath) {
                    deleteTargetPath = filePath;
                    wallpaperDeleteProc.command = ["python3", "${sicosWallpapersPy}", "--delete", filePath];
                    wallpaperDeleteProc.running = true;
                    return;
                }
                if (deletePendingPath !== "") {
                    deletePendingPath = "";
                    return;
                }
                deletePendingPath = filePath;
            }

            // Wallpaper cards: while a deletion is pending confirmation,
            // clicking cards must NOT change the wallpaper. Clicking the
            // thumbnail of the pending card cancels the confirmation; other
            // cards are ignored so the user can safely confirm or cancel.
            function onCardClicked(filePath) {
                // Ignore clicks on a card that is already fading out (its
                // deletion is in flight) so we never try to set a wallpaper
                // that is being removed
                if (deletingPaths.indexOf(filePath) !== -1) return;
                if (deletePendingPath === filePath) {
                    deletePendingPath = "";
                    return;
                }
                if (deletePendingPath !== "") {
                    return;
                }
                setWallpaper(filePath);
            }

            // Commands and Processes
            Process {
                id: wallpaperSetProc
                running: false
                onExited: {
                    // Update current wallpaper state
                }
            }

            Process {
                id: wallpaperRandomProc
                command: ["python3", "${sicosWallpapersPy}", "--random"]
                running: false
                stdout: StdioCollector {
                    onStreamFinished: {
                        if (text.trim() === "") return;
                        // The backend reports a JSON map of output -> applied wallpaper
                        // (one different image per monitor when targeting all outputs)
                        try {
                            var map = JSON.parse(text.trim());
                            for (var out in map) {
                                popupContentWallpaper.outputWallpapers[out] = map[out];
                                popupContentWallpaper.currentWallpaperPath = map[out];
                            }
                        } catch (e) {
                            // Backwards compatible plain-path output
                            popupContentWallpaper.currentWallpaperPath = text.trim();
                            if (popupContentWallpaper.selectedOutput !== "All Outputs") {
                                popupContentWallpaper.outputWallpapers[popupContentWallpaper.selectedOutput] = text.trim();
                            }
                        }
                    }
                }
            }

            // Thumbnail Generator (background helper for missing thumbnails)
            Process {
                id: thumbGenProc
                running: false
            }

            // Wallpaper deletion (backend resolves symlinks and purges cached
            // thumbs). On success the backend prints the removed paths as
            // JSON; those cards fade out first, then deleteFadeTimer drops
            // their rows so the grid reflows smoothly. An empty stdout means
            // the deletion failed (errors go to stderr only), so fall back to
            // a full refresh to resync with the disk.
            Process {
                id: wallpaperDeleteProc
                command: ["python3", "${sicosWallpapersPy}", "--delete"]
                running: false
                stdout: StdioCollector {
                    onStreamFinished: {
                        var t = text.trim();
                        if (t === "") {
                            popupContentWallpaper.deletingPaths = [];
                            popupContentWallpaper.deletePendingPath = "";
                            popupContentWallpaper.deleteTargetPath = "";
                            popupContentWallpaper.refreshList();
                            return;
                        }
                        try {
                            var data = JSON.parse(t);
                            // Fade the affected cards out, then remove their
                            // rows once the fade finishes (deleteFadeTimer).
                            // Accumulate rather than overwrite so a second
                            // deletion confirmed before the first fade-timer
                            // fires doesn't un-fade the first card.
                            var newPaths = data.deleted || [];
                            var merged = popupContentWallpaper.deletingPaths.slice();
                            for (var i = 0; i < newPaths.length; i++) {
                                if (merged.indexOf(newPaths[i]) === -1) merged.push(newPaths[i]);
                            }
                            popupContentWallpaper.deletingPaths = merged;
                            popupContentWallpaper.deletePendingPath = "";
                            popupContentWallpaper.deleteTargetPath = "";
                            deleteFadeTimer.start();
                        } catch (e) {
                            console.log("Error parsing wallpaper delete JSON:", e);
                            popupContentWallpaper.deletingPaths = [];
                            popupContentWallpaper.deletePendingPath = "";
                            popupContentWallpaper.deleteTargetPath = "";
                            popupContentWallpaper.refreshList();
                        }
                    }
                }
            }

            // Fires once the delete fade-out has finished, then removes the
            // rows from the grid so the remaining cards reflow into place
            Timer {
                id: deleteFadeTimer
                interval: 220
                repeat: false
                onTriggered: {
                    popupContentWallpaper.applyDeletion(popupContentWallpaper.deletingPaths);
                    popupContentWallpaper.deletingPaths = [];
                }
            }

            // Batch Thumbnail Generator Process. The flag must match the backend
            // argument (--batch-thumbs): an unknown flag makes argparse exit(2)
            // instantly, and onExited then re-triggered the list scan, feeding an
            // endless rescan loop that rebuilt the whole grid every ~1.5s.
            Process {
                id: batchThumbGenProc
                command: ["python3", "${sicosWallpapersPy}", "--batch-thumbs"]
                running: false
                onExited: {
                    // Refresh wallpaper list to pick up generated thumbnails
                    wallpaperListProc.running = true;
                }
            }

            Timer {
                id: batchThumbsTimer
                interval: 1500
                repeat: false
                onTriggered: {
                    if (!batchThumbGenProc.running) {
                        batchThumbGenProc.running = true;
                    }
                }
            }

            Process {
                id: wallpaperListProc
                command: ["python3", "${sicosWallpapersPy}", "--list"]
                running: false
                stdout: StdioCollector {
                    onStreamFinished: {
                        if (text !== "") {
                            try {
                                var data = JSON.parse(text);
                                popupContentWallpaper.wallpapersDirPath = data.wallpapersDir || "${config.home.homeDirectory}/.config/sicos/wallpapers";
                                popupContentWallpaper.currentWallpaperPath = data.current || "";
                                popupContentWallpaper.folderList = data.folders || ["All"];
                                popupContentWallpaper.allItems = data.items || [];

                                // Populate available outputs
                                var rawOutputs = data.outputs || [];
                                var outs = ["All Outputs"];
                                for (var o = 0; o < rawOutputs.length; o++) {
                                    outs.push(rawOutputs[o]);
                                }
                                popupContentWallpaper.outputList = outs;
                                if (data.outputWallpapers) {
                                    popupContentWallpaper.outputWallpapers = data.outputWallpapers;
                                }
                                if (popupContentWallpaper.outputList.indexOf(popupContentWallpaper.selectedOutput) === -1) {
                                    popupContentWallpaper.selectedOutput = "All Outputs";
                                }

                                popupContentWallpaper.filterItems();
                                // Only schedule another thumbnail pass while some
                                // wallpaper still lacks a cached thumbnail. Restarting
                                // unconditionally made the rescan -> batch-thumbs ->
                                // rescan cycle run forever; every pass rebuilds the
                                // whole grid model (filterItems), destroying and
                                // recreating all delegates, so a hovered card lost its
                                // zoom and snapped back to normal size under a
                                // stationary cursor. This guard stops the cycle once
                                // the cache is warm, keeping the grid (and hover
                                // state) stable.
                                var needsThumbs = false;
                                for (var ti = 0; ti < popupContentWallpaper.allItems.length; ti++) {
                                    if (!popupContentWallpaper.allItems[ti].hasThumb) {
                                        needsThumbs = true;
                                        break;
                                    }
                                }
                                if (needsThumbs) {
                                    batchThumbsTimer.restart();
                                }
                            } catch (e) {
                                console.log("Error parsing wallpaper list JSON:", e);
                            }
                            popupContentWallpaper.isScanning = false;
                        }
                    }
                }
            }

            // Background source
            Rectangle {
                id: bgSourceWallpaper
                anchors.fill: parent
                color: "#F0${c.base01}"
                visible: false
            }

            // Ambient Background Mask (Body + Beak)
            Item {
                id: bgMaskWallpaper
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
                    y: 12 - 10
                    x: {
                        if (root.wallpaperButtonX > 0) {
                            let popupLeftEdge = (root.width - 10) - wallpaperPopup.implicitWidth;
                            let calculatedX = root.wallpaperButtonX - popupLeftEdge - (width / 2);
                            return Math.max(20, Math.min(wallpaperPopup.implicitWidth - 40, calculatedX));
                        }
                        return parent.width - 160;
                    }
                }
            }

            // The final masked background
            OpacityMask {
                anchors.fill: parent
                source: bgSourceWallpaper
                maskSource: bgMaskWallpaper
            }

            ColumnLayout {
                id: wallpaperMainColumn
                anchors.fill: parent
                anchors.margins: 18
                anchors.topMargin: 26
                spacing: 12

                // Header Row: Title vertically centered, action buttons at right
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    ColumnLayout {
                        spacing: 2
                        Layout.alignment: Qt.AlignVCenter

                        Text {
                            text: "Wallpaper Gallery"
                            color: "#${c.base05}"
                            font.family: "${fontName}"
                            font.pixelSize: 18
                        }
                        Text {
                            text: galleryModel.count + " wallpapers available"
                            color: "#${c.base04}"
                            font.family: "${fontName}"
                            font.pixelSize: 13
                        }
                    }

                    // Spacer to push action buttons to the right
                    Item {
                        Layout.fillWidth: true
                    }

                    // Random Wallpaper Button
                    Rectangle {
                        width: 32; height: 32; radius: 16
                        color: randArea.containsMouse ? "#${c.base03}" : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: ""
                            color: "#${c.base05}"
                            font.family: "${fontName}"
                            font.pixelSize: 17
                        }
                        MouseArea {
                            id: randArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: popupContentWallpaper.setRandom()
                        }
                    }

                    // Rescan / Refresh Button
                    Rectangle {
                        width: 32; height: 32; radius: 16
                        color: rescanArea.containsMouse ? "#${c.base03}" : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: ""
                            color: popupContentWallpaper.isScanning ? "#${c.base0A}" : "#${c.base05}"
                            font.family: "${fontName}"
                            font.pixelSize: 17
                        }
                        MouseArea {
                            id: rescanArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: popupContentWallpaper.refreshList()
                        }
                    }
                }

                // Info Banner: Directory Path
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    radius: 10
                    color: "#${c.base02}"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 8

                        Text {
                            text: ""
                            color: "#${c.base0D}"
                            font.family: "${fontName}"
                            font.pixelSize: 16
                        }

                        Text {
                            text: popupContentWallpaper.wallpapersDirPath
                            color: "#${c.base05}"
                            font.family: "${fontName}"
                            font.pixelSize: 13
                            Layout.fillWidth: true
                            elide: Text.ElideMiddle
                        }

                        // Open folder in Nautilus button
                        Rectangle {
                            width: 30; height: 30; radius: 6
                            color: openFolderArea.containsMouse ? "#33${c.base0D}" : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: ""
                                color: "#${c.base0D}"
                                font.family: "${fontName}"
                                font.pixelSize: 16
                            }
                            MouseArea {
                                id: openFolderArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    cmdRunner.exec(["nautilus", popupContentWallpaper.wallpapersDirPath]);
                                    root.closePopup("wallpaper");
                                }
                            }
                        }
                    }
                }

                // Search & Filter Row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    // Search input
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        radius: 8
                        color: "#${c.base02}"
                        border.color: searchInput.activeFocus ? "#${c.base0D}" : "#${c.base03}"
                        border.width: 1

                        TapHandler {
                            onTapped: searchInput.forceActiveFocus()
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            spacing: 8

                            Text {
                                text: ""
                                color: "#${c.base04}"
                                font.family: "${fontName}"
                                font.pixelSize: 15
                            }

                            TextInput {
                                id: searchInput
                                Layout.fillWidth: true
                                color: "#${c.base05}"
                                font.family: "${fontName}"
                                font.pixelSize: 14
                                clip: true
                                selectByMouse: true
                                focus: false
                                onTextChanged: {
                                    popupContentWallpaper.searchText = text;
                                    popupContentWallpaper.filterItems();
                                }

                                Text {
                                    text: "Search wallpaper..."
                                    color: "#${c.base04}"
                                    font.family: "${fontName}"
                                    font.pixelSize: 14
                                    visible: !searchInput.text && !searchInput.activeFocus
                                }
                            }

                            // Clear button
                            Text {
                                text: "✕"
                                color: "#${c.base04}"
                                font.family: "${fontName}"
                                font.pixelSize: 14
                                visible: searchInput.text !== ""
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        searchInput.text = "";
                                        searchInput.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }
                }

                // Settings Row: Output & Resize Mode Selectors
                RowLayout {
                    id: settingsRow
                    Layout.fillWidth: true
                    spacing: 8
                    z: 200

                    // Output Selector Dropdown
                    Rectangle {
                        id: outputSelectorBox
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: 8
                        color: "#${c.base02}"
                        border.color: popupContentWallpaper.openDropdownIndex === 1 ? "#${c.base0D}" : "#${c.base03}"
                        border.width: 1
                        z: popupContentWallpaper.openDropdownIndex === 1 ? 200 : 1

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 6

                            Text {
                                text: "󰍹"
                                color: "#${c.base0D}"
                                font.family: "${fontName}"
                                font.pixelSize: 14
                            }

                            Text {
                                text: "Output:"
                                color: "#${c.base04}"
                                font.family: "${fontName}"
                                font.pixelSize: 12
                            }

                            Text {
                                text: popupContentWallpaper.selectedOutput
                                color: "#${c.base05}"
                                font.family: "${fontName}"
                                font.pixelSize: 12
                                font.bold: true
                                Layout.fillWidth: true
                                elide: Text.ElideMiddle
                            }

                            Text {
                                text: popupContentWallpaper.openDropdownIndex === 1 ? "󰅃" : "󰅀"
                                color: "#${c.base0D}"
                                font.family: "${fontName}"
                                font.pixelSize: 12
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (popupContentWallpaper.openDropdownIndex === 1) {
                                    popupContentWallpaper.openDropdownIndex = -1;
                                } else {
                                    popupContentWallpaper.openDropdownIndex = 1;
                                }
                            }
                        }

                    }

                    // Resize Mode Selector Dropdown
                    Rectangle {
                        id: resizeSelectorBox
                        Layout.preferredWidth: 170
                        Layout.preferredHeight: 34
                        radius: 8
                        color: "#${c.base02}"
                        border.color: popupContentWallpaper.openDropdownIndex === 2 ? "#${c.base0D}" : "#${c.base03}"
                        border.width: 1
                        z: popupContentWallpaper.openDropdownIndex === 2 ? 200 : 1

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 6

                            Text {
                                text: "󰹑"
                                color: "#${c.base0D}"
                                font.family: "${fontName}"
                                font.pixelSize: 14
                            }

                            Text {
                                text: "Resize:"
                                color: "#${c.base04}"
                                font.family: "${fontName}"
                                font.pixelSize: 12
                            }

                            Text {
                                text: popupContentWallpaper.selectedResize
                                color: "#${c.base05}"
                                font.family: "${fontName}"
                                font.pixelSize: 12
                                font.bold: true
                                Layout.fillWidth: true
                            }

                            Text {
                                text: popupContentWallpaper.openDropdownIndex === 2 ? "󰅃" : "󰅀"
                                color: "#${c.base0D}"
                                font.family: "${fontName}"
                                font.pixelSize: 12
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (popupContentWallpaper.openDropdownIndex === 2) {
                                    popupContentWallpaper.openDropdownIndex = -1;
                                } else {
                                    popupContentWallpaper.openDropdownIndex = 2;
                                }
                            }
                        }

                    }
                }

                // Folder category chips (horizontal scroll)
                Flickable {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 32
                    contentWidth: folderRow.implicitWidth
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Row {
                        id: folderRow
                        spacing: 6

                        Repeater {
                            model: popupContentWallpaper.folderList
                            delegate: Rectangle {
                                height: 28
                                width: chipText.implicitWidth + 18
                                radius: 14
                                color: popupContentWallpaper.activeFolder === modelData ? "#${c.base0D}" : (chipArea.containsMouse ? "#${c.base03}" : "#${c.base02}")

                                Text {
                                    id: chipText
                                    anchors.centerIn: parent
                                    text: modelData
                                    color: popupContentWallpaper.activeFolder === modelData ? "#${c.base00}" : "#${c.base05}"
                                    font.family: "${fontName}"
                                    font.pixelSize: 13
                                    font.bold: popupContentWallpaper.activeFolder === modelData
                                }

                                MouseArea {
                                    id: chipArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        popupContentWallpaper.activeFolder = modelData;
                                        popupContentWallpaper.filterItems();
                                    }
                                }
                            }
                        }
                    }
                }

                // Wallpaper Grid View
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    GridView {
                        id: wallpaperGrid
                        anchors.fill: parent
                        clip: true
                        cellWidth: Math.floor((width - 16) / 3)
                        cellHeight: Math.round(((width - 16) / 3) * 0.65)
                        boundsBehavior: Flickable.StopAtBounds
                        model: galleryModel

                        // Deleting a wallpaper fades the card out first (driven
                        // by deletingPaths + the delegate's opacity/scale
                        // Behavior), then removes only its row from the model,
                        // so the remaining cards slide into the freed space
                        // instead of the whole grid reloading. Deliberately NO
                        // `remove:` transition here: filterItems() rebuilds the
                        // model with clear()+append() on every search keystroke,
                        // and ListModel.clear() emits rowsRemoved, which would
                        // animate every card out while typing.
                        removeDisplaced: Transition {
                            NumberAnimation { properties: "x,y"; duration: 220; easing.type: Easing.OutCubic }
                        }

                        ScrollBar.vertical: ScrollBar {
                            id: scrollBar
                            policy: ScrollBar.AlwaysOn
                            interactive: true
                            width: 14
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: parent.right

                            background: Rectangle {
                                implicitWidth: 14
                                radius: 7
                                color: "#33${c.base02}"
                            }

                            contentItem: Rectangle {
                                implicitWidth: 10
                                radius: 5
                                anchors.horizontalCenter: parent.horizontalCenter
                                color: scrollBar.pressed ? "#${c.base0D}" : (scrollBar.hovered ? "#CC${c.base0D}" : "#80${c.base04}")
                            }
                        }

                        delegate: Item {
                            id: cardDelegate
                            width: wallpaperGrid.cellWidth
                            height: wallpaperGrid.cellHeight
                            z: isHoveredZoomed ? 100 : 1

                            property bool isHoveredZoomed: false

                            // Soft fade-out while this card is being deleted.
                            // The Behaviors only animate on change, so delegates
                            // created during search filtering (deletingPaths is
                            // empty) start fully opaque - typing stays snappy.
                            opacity: popupContentWallpaper.deletingPaths.indexOf(model.path) !== -1 ? 0 : 1
                            scale: popupContentWallpaper.deletingPaths.indexOf(model.path) !== -1 ? 0.9 : 1.0
                            transformOrigin: Item.Center
                            Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                            Timer {
                                id: hoverZoomTimer
                                interval: 250
                                repeat: false
                                onTriggered: {
                                    if (cardHover.hovered) {
                                        cardDelegate.isHoveredZoomed = true;
                                    }
                                }
                            }

                            Rectangle {
                                id: cardBody
                                anchors.fill: parent
                                anchors.margins: 4
                                radius: 8
                                color: "#${c.base02}"
                                border.color: {
                                    var currentForSel = (popupContentWallpaper.selectedOutput !== "All Outputs" && popupContentWallpaper.outputWallpapers[popupContentWallpaper.selectedOutput]) ? popupContentWallpaper.outputWallpapers[popupContentWallpaper.selectedOutput] : popupContentWallpaper.currentWallpaperPath;
                                    var isCur = model.path === currentForSel || (popupContentWallpaper.selectedOutput === "All Outputs" && model.isCurrent);
                                    if (isCur) return "#${c.base0B}";
                                    if (cardHover.hovered) return "#${c.base0D}";
                                    return "#33${c.base03}";
                                }
                                border.width: {
                                    var currentForSel = (popupContentWallpaper.selectedOutput !== "All Outputs" && popupContentWallpaper.outputWallpapers[popupContentWallpaper.selectedOutput]) ? popupContentWallpaper.outputWallpapers[popupContentWallpaper.selectedOutput] : popupContentWallpaper.currentWallpaperPath;
                                    var isCur = model.path === currentForSel || (popupContentWallpaper.selectedOutput === "All Outputs" && model.isCurrent);
                                    return isCur || cardHover.hovered ? 2 : 1;
                                }
                                clip: true
                                scale: cardDelegate.isHoveredZoomed ? 1.14 : 1.0

                                // Card-level hover: unlike cellMouse.containsMouse this
                                // stays true while the pointer is over the delete button,
                                // so hover styling and zoom never flicker
                                HoverHandler {
                                    id: cardHover
                                    onHoveredChanged: {
                                        if (hovered) {
                                            hoverZoomTimer.start();
                                        } else {
                                            hoverZoomTimer.stop();
                                            cardDelegate.isHoveredZoomed = false;
                                        }
                                    }
                                }

                                Behavior on scale {
                                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                                }

                                Image {
                                    anchors.fill: parent
                                    source: "file://" + (model.thumb || model.path)
                                    sourceSize.width: 320
                                    sourceSize.height: 180
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: true
                                }

                                // Dark gradient at bottom for text
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 24
                                    color: cardHover.hovered ? "#E6${c.base00}" : "#B3${c.base00}"

                                    Text {
                                        anchors.fill: parent
                                        anchors.leftMargin: 6
                                        anchors.rightMargin: 6
                                        text: model.name
                                        color: "#${c.base05}"
                                        font.family: "${fontName}"
                                        font.pixelSize: 10
                                        elide: Text.ElideMiddle
                                        verticalAlignment: Text.AlignVCenter
                                    }
                                }

                                // Active Checkmark Badge. Hidden while hovering:
                                // on hover the border + trash button already identify
                                // the card, so only one icon ever shows in the corner
                                // (avoids the trash+check flash right after clicking)
                                Rectangle {
                                    id: activeBadge
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 4
                                    width: 20
                                    height: 20
                                    radius: 10
                                    color: "#${c.base0B}"
                                    visible: {
                                        var currentForSel = (popupContentWallpaper.selectedOutput !== "All Outputs" && popupContentWallpaper.outputWallpapers[popupContentWallpaper.selectedOutput]) ? popupContentWallpaper.outputWallpapers[popupContentWallpaper.selectedOutput] : popupContentWallpaper.currentWallpaperPath;
                                        var isCur = model.path === currentForSel || (popupContentWallpaper.selectedOutput === "All Outputs" && model.isCurrent);
                                        return isCur && !cardHover.hovered && popupContentWallpaper.deletePendingPath !== model.path;
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: "✓"
                                        color: "#${c.base00}"
                                        font.family: "${fontName}"
                                        font.pixelSize: 12
                                        font.bold: true
                                    }
                                }

                                // Delete (trash) button, shown on hover. First click arms
                                // confirmation (red trash + check glyph); the second
                                // click (on the check) deletes. The trash icon is the
                                // same as the system monitor process rows.
                                Rectangle {
                                    id: deleteButton
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.rightMargin: 4
                                    anchors.topMargin: 4
                                    width: 20
                                    height: 20
                                    radius: 10
                                    // Stacks above cellMouse so clicks on the icon
                                    // never reach the wallpaper-set handler
                                    z: 10
                                    // Solid opaque background so the button reads clearly over the thumbnail
                                    color: deleteButtonArea.containsMouse ? "#${c.base08}" : "#E6${c.base00}"
                                    visible: cardHover.hovered || popupContentWallpaper.deletePendingPath === model.path

                                    Text {
                                        anchors.centerIn: parent
                                        // Check glyph confirms the armed state (pending deletion)
                                        text: popupContentWallpaper.deletePendingPath === model.path ? "✓" : ""
                                        color: popupContentWallpaper.deletePendingPath === model.path ? "#${c.base00}" : "#${c.base05}"
                                        font.family: "${fontName}"
                                        font.pixelSize: popupContentWallpaper.deletePendingPath === model.path ? 12 : 13
                                        font.bold: popupContentWallpaper.deletePendingPath === model.path
                                    }

                                    MouseArea {
                                        id: deleteButtonArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: popupContentWallpaper.requestDeleteWallpaper(model.path)
                                    }
                                }

                                MouseArea {
                                    id: cellMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        // Never change the wallpaper while a deletion
                                        // is pending confirmation (see onCardClicked)
                                        popupContentWallpaper.onCardClicked(model.path);
                                    }
                                }
                            }
                        }
                    }

                    // Empty state indicator
                    Text {
                        anchors.centerIn: parent
                        visible: galleryModel.count === 0 && !popupContentWallpaper.isScanning
                        text: "No wallpapers found"
                        color: "#${c.base04}"
                        font.family: "${fontName}"
                        font.pixelSize: 14
                    }
                }
            }

            // Click outside dropdowns to close them
            MouseArea {
                anchors.fill: parent
                z: 150
                visible: popupContentWallpaper.openDropdownIndex !== -1
                onClicked: popupContentWallpaper.openDropdownIndex = -1
            }

            // Floating Dropdown Overlay: Outputs List
            Rectangle {
                id: outputDropdownMenu
                z: 200
                visible: popupContentWallpaper.openDropdownIndex === 1
                x: wallpaperMainColumn.x + settingsRow.x + outputSelectorBox.x
                y: wallpaperMainColumn.y + settingsRow.y + outputSelectorBox.y + outputSelectorBox.height + 4
                width: outputSelectorBox.width
                height: Math.min(220, outputListView.contentHeight + 10)
                radius: 10
                color: "#F8${c.base01}"
                border.color: "#${c.base0D}"
                border.width: 1
                clip: true

                ListView {
                    id: outputListView
                    anchors.fill: parent
                    anchors.margins: 5
                    clip: true
                    model: popupContentWallpaper.outputList
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Rectangle {
                        width: outputListView.width
                        height: 32
                        radius: 6
                        color: outItemMouse.containsMouse ? "#${c.base03}" : (popupContentWallpaper.selectedOutput === modelData ? "#33${c.base0D}" : "transparent")

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Text {
                                text: "󰍹"
                                color: popupContentWallpaper.selectedOutput === modelData ? "#${c.base0D}" : "#${c.base04}"
                                font.family: "${fontName}"
                                font.pixelSize: 13
                            }

                            Text {
                                text: modelData
                                color: popupContentWallpaper.selectedOutput === modelData ? "#${c.base0D}" : "#${c.base05}"
                                font.family: "${fontName}"
                                font.pixelSize: 12
                                font.bold: popupContentWallpaper.selectedOutput === modelData
                                Layout.fillWidth: true
                                elide: Text.ElideMiddle
                            }

                            Text {
                                text: "✓"
                                visible: popupContentWallpaper.selectedOutput === modelData
                                color: "#${c.base0B}"
                                font.family: "${fontName}"
                                font.pixelSize: 12
                                font.bold: true
                            }
                        }

                        MouseArea {
                            id: outItemMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                popupContentWallpaper.selectedOutput = modelData;
                                popupContentWallpaper.openDropdownIndex = -1;
                                // Show the target OSD on the selected screen (or on
                                // every screen when "All Outputs" is picked) so the
                                // user knows where the wallpaper will be applied
                                var targets = [];
                                if (modelData === "All Outputs") {
                                    for (var i = 0; i < popupContentWallpaper.outputList.length; i++) {
                                        if (popupContentWallpaper.outputList[i] !== "All Outputs") targets.push(popupContentWallpaper.outputList[i]);
                                    }
                                } else {
                                    targets.push(modelData);
                                }
                                mainScope.showTargetOsd(targets);
                            }
                        }
                    }
                }
            }

            // Floating Dropdown Overlay: Resize Mode List
            Rectangle {
                id: resizeDropdownMenu
                z: 200
                visible: popupContentWallpaper.openDropdownIndex === 2
                x: wallpaperMainColumn.x + settingsRow.x + resizeSelectorBox.x
                y: wallpaperMainColumn.y + settingsRow.y + resizeSelectorBox.y + resizeSelectorBox.height + 4
                width: resizeSelectorBox.width
                height: Math.min(180, resizeListView.contentHeight + 10)
                radius: 10
                color: "#F8${c.base01}"
                border.color: "#${c.base0D}"
                border.width: 1
                clip: true

                ListView {
                    id: resizeListView
                    anchors.fill: parent
                    anchors.margins: 5
                    clip: true
                    model: popupContentWallpaper.resizeOptions
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Rectangle {
                        width: resizeListView.width
                        height: 32
                        radius: 6
                        color: resizeItemMouse.containsMouse ? "#${c.base03}" : (popupContentWallpaper.selectedResize === modelData ? "#33${c.base0D}" : "transparent")

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            Text {
                                text: "󰹑"
                                color: popupContentWallpaper.selectedResize === modelData ? "#${c.base0D}" : "#${c.base04}"
                                font.family: "${fontName}"
                                font.pixelSize: 13
                            }

                            Text {
                                text: modelData
                                color: popupContentWallpaper.selectedResize === modelData ? "#${c.base0D}" : "#${c.base05}"
                                font.family: "${fontName}"
                                font.pixelSize: 12
                                font.bold: popupContentWallpaper.selectedResize === modelData
                                Layout.fillWidth: true
                            }

                            Text {
                                text: "✓"
                                visible: popupContentWallpaper.selectedResize === modelData
                                color: "#${c.base0B}"
                                font.family: "${fontName}"
                                font.pixelSize: 12
                                font.bold: true
                            }
                        }

                        MouseArea {
                            id: resizeItemMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                popupContentWallpaper.selectedResize = modelData;
                                popupContentWallpaper.openDropdownIndex = -1;
                            }
                        }
                    }
                }
            }

            // Hover tracker using HoverHandler (Qt 6)
            HoverHandler {
                id: popupHoverWallpaper
                onHoveredChanged: {
                    if (hovered) {
                        root.wallpaperHovering = true;
                        wallpaperCloseTimer.stop();
                    } else {
                        root.wallpaperHovering = false;
                        wallpaperCloseTimer.start();
                    }
                }
            }

            Timer {
                id: wallpaperCloseTimer
                interval: 400
                repeat: false
                onTriggered: if (!root.wallpaperHovering && !searchInput.activeFocus && popupContentWallpaper.openDropdownIndex === -1) root.closePopup("wallpaper")
            }
        }
    }
  '';

  widget = ''
    Rectangle {
        id: wallpaperButton
        Layout.preferredWidth: 36
        Layout.preferredHeight: 32
        radius: 12
        color: hoverWallpaper.hovered ? "#${c.base03}" : (root.activePopup === "wallpaper" ? "#E6${c.base02}" : "#CC${c.base01}")

        Text {
            anchors.centerIn: parent
            text: "󰋩"
            color: "#${c.base05}"
            font.family: "${fontName}"
            font.pixelSize: 18
        }

        // Hover tracker using HoverHandler (Qt 6)
        HoverHandler {
            id: hoverWallpaper
            onHoveredChanged: {
                if (hovered) {
                    root.wallpaperHovering = true;
                    wallpaperCloseTimerWidget.stop();
                    wallpaperOpenTimer.start();
                } else {
                    root.wallpaperHovering = false;
                    wallpaperOpenTimer.stop();
                    wallpaperCloseTimerWidget.start();
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: false
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            onClicked: (mouse) => {
                if (mouse.button === Qt.MiddleButton) {
                    // Set random wallpaper on middle click
                    cmdRunner.exec(["python3", "${sicosWallpapersPy}", "--random"]);
                } else {
                    root.wallpaperButtonX = wallpaperButton.mapToItem(null, wallpaperButton.width / 2, 0).x;
                    root.togglePopup("wallpaper", true);
                    if (root.activePopup === "wallpaper") {
                        popupContentWallpaper.refreshList();
                    }
                }
            }
        }

        Timer {
            id: wallpaperOpenTimer
            interval: 200
            repeat: false
            onTriggered: {
                root.wallpaperButtonX = wallpaperButton.mapToItem(null, wallpaperButton.width / 2, 0).x;
                root.openPopup("wallpaper", true);
                popupContentWallpaper.refreshList();
            }
        }

        Timer {
            id: wallpaperCloseTimerWidget
            interval: 400
            repeat: false
            onTriggered: if (!root.wallpaperHovering && !searchInput.activeFocus && popupContentWallpaper.openDropdownIndex === -1) root.closePopup("wallpaper")
        }
    }
  '';
}
