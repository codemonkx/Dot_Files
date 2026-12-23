import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.WallpaperSelector.Components

Item {
    id: root

    property var widget: null
    property string searchText: ""
    property alias initialFocusItem: searchField
    property int visibleCards: 4
    readonly property int cardItemWidth: 240
    readonly property int cardItemHeight: 162
    readonly property int searchBarHeight: 38
    readonly property int cardSpacing: Constants.sizeLg
    readonly property int layoutSpacing: Constants.sizeLg

    function ensureVisible(index) {
        if (index < 0 || index >= filteredModel.count)
            return ;

        let spacing = root.cardSpacing;
        let step = root.cardItemWidth + spacing;
        let cardsPerView = root.visibleCards;
        let maxScroll = Math.max(0, (filteredModel.count - cardsPerView) * step);
        let currentX = wallView.contentX;
        let firstVisibleIndex = Math.floor((currentX + 5) / step);
        let lastVisibleIndex = firstVisibleIndex + cardsPerView - 1;
        let targetX = currentX;
        if (index < firstVisibleIndex)
            targetX = index * step;
        else if (index > lastVisibleIndex)
            targetX = (index - cardsPerView + 1) * step;
        targetX = Math.max(0, Math.min(targetX, maxScroll));
        if (Math.abs(targetX - currentX) > 1) {
            scrollAnim.stop();
            scrollAnim.from = currentX;
            scrollAnim.to = targetX;
            scrollAnim.start();
        }
    }

    function selectIndex(idx) {
        if (filteredModel.count === 0)
            return ;

        let newIdx = Math.max(0, Math.min(idx, filteredModel.count - 1));
        wallView.currentIndex = newIdx;
        root.ensureVisible(newIdx);
    }

    function handleKey(event) {
        if (event.key === Qt.Key_Right) {
            root.selectIndex(wallView.currentIndex + 1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Left) {
            root.selectIndex(wallView.currentIndex - 1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_PageDown) {
            root.selectIndex(wallView.currentIndex + 4);
            event.accepted = true;
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_PageUp) {
            root.selectIndex(wallView.currentIndex - 4);
            event.accepted = true;
        } else if (event.key === Qt.Key_Home) {
            root.selectIndex(0);
            event.accepted = true;
        } else if (event.key === Qt.Key_End) {
            root.selectIndex(filteredModel.count - 1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            let idx = wallView.currentIndex >= 0 ? wallView.currentIndex : 0;
            if (filteredModel.count > idx) {
                let wall = filteredModel.get(idx);
                setWallpaper(wall.rawPath);
                event.accepted = true;
            }
        } else if (event.key === Qt.Key_Escape) {
            if (root.widget && root.widget.close !== undefined)
                root.widget.close();
            else if (root.widget && root.widget.isOpen !== undefined)
                root.widget.isOpen = false;
            else
                AppState.activeWidget = "";
            event.accepted = true;
        }
    }

    function filterWallpapers(query) {
        scrollAnim.stop();
        wallView.contentX = 0;
        filteredModel.clear();
        query = query.toLowerCase();
        for (let i = 0; i < wallModel.count; i++) {
            let wall = wallModel.get(i);
            if (wall.name.toLowerCase().includes(query))
                filteredModel.append(wall);

        }
        if (WallpaperManager.currentWallpaper) {
            for (let j = 0; j < filteredModel.count; j++) {
                if (filteredModel.get(j).name === WallpaperManager.currentWallpaper) {
                    wallView.currentIndex = j;
                    let spacing = Constants.sizeLg;
                    let step = root.cardItemWidth + spacing;
                    let cardsPerView = 4;
                    let maxScroll = Math.max(0, (filteredModel.count - cardsPerView) * step);
                    let initialX = (j >= cardsPerView) ? ((j - cardsPerView + 1) * step) : 0;
                    wallView.contentX = Math.max(0, Math.min(initialX, maxScroll));
                    return ;
                }
            }
        }
        if (filteredModel.count > 0)
            wallView.currentIndex = 0;
        else
            wallView.currentIndex = -1;
    }

    function setWallpaper(targetPath) {
        if (!targetPath)
            return ;

        let parts = targetPath.split('/');
        let wallName = parts[parts.length - 1];
        WallpaperManager.applyWallpaperWithSync(wallName, targetPath);
        if (root.widget && root.widget.close !== undefined)
            root.widget.close();
        else if (root.widget && root.widget.isOpen !== undefined)
            root.widget.isOpen = false;
        else
            AppState.activeWidget = "";
    }

    function resetWallpaperSelector() {
        scrollAnim.stop();
        wallView.contentX = 0;
        searchField.text = "";
        if (wallModel.count > 0)
            filterWallpapers("");

        loadWallpapersProc.lines = [];
        loadWallpapersProc.running = true;
        searchField.forceActiveFocus();
    }

    implicitWidth: (visibleCards * cardItemWidth) + Math.max(0, (visibleCards - 1) * cardSpacing)
    implicitHeight: searchBarHeight + layoutSpacing + cardItemHeight
    width: implicitWidth
    height: implicitHeight
    focus: true
    Keys.priority: Keys.BeforeItem
    Keys.onPressed: (event) => {
        return root.handleKey(event);
    }
    Component.onCompleted: {
        resetWallpaperSelector();
    }

    NumberAnimation {
        id: scrollAnim

        target: wallView
        property: "contentX"
        duration: Constants.animSlow
        easing.type: Easing.OutQuint
    }

    ListModel {
        id: wallModel
    }

    ListModel {
        id: filteredModel
    }

    Process {
        id: loadWallpapersProc

        property var lines: []

        command: ["python3", "-c", "import hashlib, json, os, subprocess\nsf=os.path.expanduser('~/.config/hypr/wallpaper_sources.json')\nsrcs=json.load(open(sf)) if os.path.exists(sf) else ['~/Pictures/Wallpapers']\nimg_exts=('.jpg','.jpeg','.png','.webp','.gif')\nvid_exts=('.mp4','.webm','.mkv','.mov','.m4v')\ntdir=os.path.expanduser('~/.cache/quickshell/video_thumbs')\nos.makedirs(tdir, exist_ok=True)\nseen=set()\nfor s in srcs:\n d=os.path.normpath(os.path.expanduser(str(s).strip()))\n if not os.path.isdir(d): continue\n for r,_,fs in os.walk(d):\n  if '.git' in r: continue\n  for f in fs:\n   fl=f.lower()\n   if not (fl.endswith(img_exts) or fl.endswith(vid_exts)): continue\n   p=os.path.join(r,f)\n   if p in seen: continue\n   seen.add(p)\n   is_vid=fl.endswith(vid_exts)\n   is_live='1' if (is_vid or fl.endswith('.gif')) else '0'\n   thumb=p\n   if is_vid:\n    h=hashlib.sha256(p.encode()).hexdigest()[:16]\n    thumb=os.path.join(tdir, h+'.jpg')\n    if not os.path.isfile(thumb):\n     subprocess.run(['ffmpeg','-y','-loglevel','error','-ss','00:00:01','-i',p,'-vframes','1','-q:v','3',thumb], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)\n     if not os.path.isfile(thumb):\n      subprocess.run(['ffmpeg','-y','-loglevel','error','-i',p,'-vframes','1','-q:v','3',thumb], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)\n     if not os.path.isfile(thumb): thumb=p\n   print(p + '|' + thumb + '|' + is_live)"]
        onExited: function(exitCode) {
            let sortedLines = lines.sort(function(a, b) {
                return a.name.localeCompare(b.name);
            });
            let changed = (sortedLines.length !== wallModel.count);
            if (!changed) {
                for (let k = 0; k < sortedLines.length; k++) {
                    if (sortedLines[k].rawPath !== wallModel.get(k).rawPath) {
                        changed = true;
                        break;
                    }
                }
            }
            if (changed || wallModel.count === 0) {
                wallModel.clear();
                for (let i = 0; i < sortedLines.length; i++) {
                    wallModel.append(sortedLines[i]);
                }
                filterWallpapers(searchField.text);
            }
            lines = [];
        }

        stdout: SplitParser {
            onRead: function(data) {
                let linesArr = data.split('\n');
                for (let i = 0; i < linesArr.length; i++) {
                    let line = linesArr[i].trim();
                    if (line !== "") {
                        let fields = line.split('|');
                        let rawPath = fields[0];
                        let thumbPath = (fields.length > 1 && fields[1]) ? fields[1] : rawPath;
                        let isLive = (fields.length > 2 && fields[2] === "1");
                        let parts = rawPath.split('/');
                        let fileName = parts[parts.length - 1];
                        loadWallpapersProc.lines.push({
                            "filePath": "file://" + thumbPath,
                            "rawPath": rawPath,
                            "name": fileName,
                            "isLive": isLive
                        });
                    }
                }
            }
        }

    }

    ColumnLayout {
        anchors.fill: parent
        spacing: root.layoutSpacing

        Item {
            id: topSearchContainer

            Layout.fillWidth: true
            Layout.preferredHeight: 38
            visible: !SettingsService.barConvexMode
        }

        Item {
            id: wallContainer

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: root.cardItemHeight

            GhostEmptyState {
                anchors.centerIn: parent
                visible: filteredModel.count === 0 && !loadWallpapersProc.running
                text: searchField.text === "" ? "No wallpapers in ~/Pictures/Wallpapers" : "No wallpapers found"
                isAnimating: visible
            }

            ListView {
                id: wallView

                anchors.fill: parent
                orientation: ListView.Horizontal
                spacing: Constants.sizeLg
                clip: true
                model: filteredModel
                currentIndex: -1
                highlightFollowsCurrentItem: false
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.HorizontalFlick
                visible: filteredModel.count > 0

                add: Transition {
                    NumberAnimation {
                        properties: "opacity"
                        from: 0
                        to: 1
                        duration: Constants.animNormal
                        easing.type: Easing.OutQuint
                    }

                }

                populate: Transition {
                    NumberAnimation {
                        properties: "opacity"
                        from: 0
                        to: 1
                        duration: Constants.animNormal
                        easing.type: Easing.OutQuint
                    }

                }

                delegate: WallpaperCardDelegate {
                    selectorRoot: root
                    targetView: wallView
                }

                ScrollBar.horizontal: ScrollBar {
                    policy: ScrollBar.AlwaysOff
                }

            }

        }

        Item {
            id: bottomSearchContainer

            Layout.fillWidth: true
            Layout.preferredHeight: 38
            visible: SettingsService.barConvexMode
        }

    }

    ThemedSearchBar {
        id: searchField

        parent: SettingsService.barConvexMode ? bottomSearchContainer : topSearchContainer
        anchors.fill: parent
        preferredHeight: 38
        placeholderText: "Search wallpapers..."
        customSize: Constants.sizeMd
        onSearchRequested: (text) => {
            return root.filterWallpapers(text);
        }
        textField.Keys.onPressed: (event) => {
            return root.handleKey(event);
        }
    }

}
