import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Core.Utils
import qs.Modules.Settings.Components

AppContainer {
    id: appearanceRoot

    property bool showingDark: true
    property var availableFonts: ["Geist"]
    property var availableMonoFonts: []
    property string currentFontName: SettingsService.fontFamily || "Geist"
    property int currentFontSize: Math.round(11 * SettingsService.fontScale) || 11

    function applyFont() {
        SettingsService.fontFamily = appearanceRoot.currentFontName;
        SettingsService.applyFont(appearanceRoot.currentFontName, appearanceRoot.currentFontSize);
    }

    // The terminal font only reaches Kitty when the components that carry it
    // are enabled, so the reason is shown when it will not be applied.
    function kittyFontDescription() {
        if (!ComponentService.isEnabled("font-sync"))
            return "Not applied: the font synchronization component is disabled";

        if (!ComponentService.isEnabled("kitty"))
            return "Not applied: the kitty component is disabled";

        return "Font used by the terminal";
    }

    onShowingDarkChanged: {
        if (!Theme.generateFromWallpaper) {
            let t = Theme.themes[0];
            let baseName = Theme.currentScheme.replace(" Light", "");
            for (let i = 0; i < Theme.themes.length; i++) {
                if (Theme.themes[i].name === baseName) {
                    t = Theme.themes[i];
                    break;
                }
            }
            let scheme = showingDark ? t.dark : t.light;
            Theme.applyScheme(scheme);
        } else {
            Theme.applyWallpaperTheme(showingDark);
        }
    }
    Component.onCompleted: {
        showingDark = ColorUtils.isDark(Theme.bg);
        if (appearanceRoot.availableFonts.indexOf(appearanceRoot.currentFontName) === -1) {
            let arr = appearanceRoot.availableFonts.slice();
            arr.unshift(appearanceRoot.currentFontName);
            appearanceRoot.availableFonts = arr;
        }
    }

    Connections {
        function onBgChanged() {
            appearanceRoot.showingDark = ColorUtils.isDark(Theme.bg);
        }

        target: Theme
    }

    Connections {
        function onFontFamilyChanged() {
            if (appearanceRoot.currentFontName !== SettingsService.fontFamily)
                appearanceRoot.currentFontName = SettingsService.fontFamily || "Geist";

        }

        function onFontScaleChanged() {
            appearanceRoot.currentFontSize = Math.round(11 * SettingsService.fontScale) || 11;
        }

        target: SettingsService
    }

    Process {
        id: fetchFontsProc

        command: ["sh", "-c", "fc-list : family | cut -d, -f1 | sort -u"]
        Component.onCompleted: running = true

        stdout: SplitParser {
            onRead: (data) => {
                if (data) {
                    let lines = data.split('\n').map((x) => {
                        return x.trim();
                    }).filter((x) => {
                        return x !== "";
                    });
                    let arr = appearanceRoot.availableFonts.slice();
                    let changed = false;
                    lines.forEach((l) => {
                        if (arr.indexOf(l) === -1) {
                            arr.push(l);
                            changed = true;
                        }
                    });
                    if (arr.indexOf(appearanceRoot.currentFontName) === -1) {
                        arr.unshift(appearanceRoot.currentFontName);
                        changed = true;
                    }
                    if (changed)
                        appearanceRoot.availableFonts = arr;

                }
            }
        }

    }

    Process {
        id: fetchMonoFontsProc

        // A terminal needs a monospace font, so only those are offered.
        command: ["sh", "-c", "fc-list :spacing=100 family | cut -d, -f1 | sort -u"]
        Component.onCompleted: running = true

        stdout: SplitParser {
            onRead: (data) => {
                if (!data)
                    return ;

                let lines = data.split('\n').map((x) => {
                    return x.trim();
                }).filter((x) => {
                    return x !== "";
                });
                let arr = appearanceRoot.availableMonoFonts.slice();
                let changed = false;
                lines.forEach((l) => {
                    if (arr.indexOf(l) === -1) {
                        arr.push(l);
                        changed = true;
                    }
                });
                // The font in use is always offered, even when fontconfig
                // does not know it.
                let current = SettingsService.kittyFontFamily;
                if (current && arr.indexOf(current) === -1) {
                    arr.unshift(current);
                    changed = true;
                }
                if (changed)
                    appearanceRoot.availableMonoFonts = arr;

            }
        }

    }

    AppGroup {
        title: "Color Theme"
        icon: "color-palette"

        SettingToggle {
            label: "Dynamic Colors"
            description: "Generate color scheme from current wallpaper"
            bindTarget: Theme
            bindProperty: "generateFromWallpaper"
            onCheckedChanged: {
                // The toggle writes generateFromWallpaper itself, so only the
                // side effect of regenerating the scheme is left to do.
                if (checked === Theme.generateFromWallpaper) {
                    if (checked) {
                        if (WallpaperManager.currentWallpaperPath !== "")
                            Theme.generateTheme(WallpaperManager.currentWallpaperPath);

                    } else {
                        let t = Theme.themes[0];
                        let baseName = Theme.currentScheme.replace(" Light", "");
                        for (let i = 0; i < Theme.themes.length; i++) {
                            if (Theme.themes[i].name === baseName) {
                                t = Theme.themes[i];
                                break;
                            }
                        }
                        let scheme = appearanceRoot.showingDark ? t.dark : t.light;
                        Theme.applyScheme(scheme);
                    }
                }
            }
        }

        ColorVariantPicker {
            visible: Theme.generateFromWallpaper && Theme.wallpaperVariants.length > 1
            label: "Wallpaper Color"
            description: "Accent color taken from the current wallpaper"
            variants: Theme.wallpaperVariants
            currentIndex: Theme.wallpaperVariant
            onActivated: (index) => {
                Theme.selectWallpaperVariant(index);
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeSm
            enabled: !Theme.generateFromWallpaper
            opacity: enabled ? 1 : 0.45

            RowLayout {
                Layout.fillWidth: true

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    ThemedText {
                        text: "Color Palette"
                        customSize: Constants.sizeMd
                        font.weight: Font.Medium
                        color: Theme.fg
                    }

                    ThemedText {
                        text: "Pick a built-in palette when dynamic colors are off"
                        customSize: Constants.sizeSm
                        color: Theme.muted
                    }
                }
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 3
                columnSpacing: Constants.sizeSm
                rowSpacing: Constants.sizeSm

                Repeater {
                    model: Theme.themes

                    delegate: Rectangle {
                        id: swatchCard

                        readonly property var schemeObj: appearanceRoot.showingDark ? modelData.dark : modelData.light
                        readonly property bool isSelected: Theme.currentScheme.replace(" Light", "") === modelData.name

                        Layout.fillWidth: true
                        Layout.preferredHeight: 68
                        radius: Constants.sizeLg
                        color: isSelected ? Theme.bgAccent : (swatchHover.hovered ? Theme.bgTertiary : Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.03))
                        border.width: isSelected ? 2 : 1
                        border.color: isSelected ? Theme.accent : Theme.border

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: Constants.sizeSm
                            spacing: Constants.sizeXs

                            Row {
                                spacing: 5

                                Rectangle {
                                    width: 16
                                    height: 16
                                    radius: 8
                                    color: swatchCard.schemeObj.bg
                                    border.width: 1
                                    border.color: Qt.rgba(1, 1, 1, 0.2)
                                }

                                Rectangle {
                                    width: 16
                                    height: 16
                                    radius: 8
                                    color: swatchCard.schemeObj.accent
                                    border.width: 1
                                    border.color: Qt.rgba(0, 0, 0, 0.2)
                                }

                                Rectangle {
                                    visible: String(swatchCard.schemeObj.accentComplementary).toLowerCase() !== String(swatchCard.schemeObj.accent).toLowerCase()
                                    width: 16
                                    height: 16
                                    radius: 8
                                    color: swatchCard.schemeObj.accentComplementary
                                }
                            }

                            ThemedText {
                                text: modelData.name
                                customSize: 13
                                font.weight: swatchCard.isSelected ? Font.Bold : Font.Medium
                                color: swatchCard.isSelected ? Theme.accent : Theme.fg
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        HoverHandler {
                            id: swatchHover
                            cursorShape: Qt.PointingHandCursor
                        }

                        TapHandler {
                            onTapped: {
                                if (!Theme.generateFromWallpaper)
                                    Theme.applyScheme(swatchCard.schemeObj);
                            }
                        }
                    }
                }
            }
        }

        SettingToggle {
            label: "Dark Mode"
            description: "Use dark variant of the selected theme"
            bindTarget: appearanceRoot
            bindProperty: "showingDark"
        }

        SettingSpinBox {
            label: "Shell & Bar Opacity"
            description: "Background opacity of the bar, popups, and shell panels"
            from: 50
            to: 100
            stepSize: 5
            defaultValue: 100
            suffix: "%"
            decimals: 0
            value: Math.round(Theme.bgOpacity * 100)
            onMoved: (val) => {
                Theme.bgOpacity = Math.round(val) / 100;
                Theme.saveScheme();
            }
        }

    }

    AppGroup {
        title: "Fonts"
        icon: "font"

        ThemedSelect {
            id: fontSelect

            function updateSelection() {
                for (let i = 0; i < appearanceRoot.availableFonts.length; i++) {
                    if (appearanceRoot.availableFonts[i] === appearanceRoot.currentFontName) {
                        fontSelect.currentIndex = i;
                        return ;
                    }
                }
                fontSelect.currentIndex = 0;
            }

            label: "System Font"
            description: "Global font for GTK, Qt and Shell"
            comboWidth: 260
            searchable: true
            model: appearanceRoot.availableFonts
            Component.onCompleted: updateSelection()
            onModelChanged: updateSelection()
            onActivated: (index) => {
                let newFont = model[index];
                if (appearanceRoot.currentFontName !== newFont) {
                    appearanceRoot.currentFontName = newFont;
                    appearanceRoot.applyFont();
                }
            }

            Connections {
                function onCurrentFontNameChanged() {
                    fontSelect.updateSelection();
                }

                target: appearanceRoot
            }

        }

        ThemedSelect {
            id: kittyFontSelect

            function updateSelection() {
                for (let i = 0; i < appearanceRoot.availableMonoFonts.length; i++) {
                    if (appearanceRoot.availableMonoFonts[i] === SettingsService.kittyFontFamily) {
                        kittyFontSelect.currentIndex = i;
                        return ;
                    }
                }
                kittyFontSelect.currentIndex = 0;
            }

            label: "Terminal Font"
            description: appearanceRoot.kittyFontDescription()
            comboWidth: 260
            searchable: true
            model: appearanceRoot.availableMonoFonts
            Component.onCompleted: updateSelection()
            onModelChanged: updateSelection()
            onActivated: (index) => {
                let newFont = model[index];
                if (SettingsService.kittyFontFamily !== newFont) {
                    SettingsService.kittyFontFamily = newFont;
                    SettingsService.applyKittyFont(newFont);
                }
            }

            Connections {
                function onKittyFontFamilyChanged() {
                    kittyFontSelect.updateSelection();
                }

                target: SettingsService
            }

        }

        SettingSpinBox {
            label: "Global Font Scale"
            description: "Scales fonts across Quickshell, GTK, Qt and the terminals"
            from: 0.7
            to: 2.5
            stepSize: 0.05
            value: SettingsService.fontScale
            suffix: "x"
            decimals: 2
            onMoved: (val) => {
                let newSize = Math.round(11 * val);
                if (appearanceRoot.currentFontSize !== newSize) {
                    appearanceRoot.currentFontSize = newSize;
                    SettingsService.fontScale = val;
                    appearanceRoot.applyFont();
                } else {
                    SettingsService.fontScale = val;
                }
            }
        }

    }

    AppGroup {
        title: "Lock Screen Profile"
        icon: "lock"

        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeMd

            Rectangle {
                width: 48
                height: 48
                radius: 24
                color: Theme.bgSecondary
                border.width: 1.5
                border.color: facePreview.visible ? Theme.accent : Theme.border
                clip: true

                Image {
                    id: facePreview

                    anchors.fill: parent
                    source: "file://" + Quickshell.env("HOME") + "/.face?" + SettingsService.faceRevision
                    cache: false
                    fillMode: Image.PreserveAspectCrop
                    mipmap: true
                    visible: status === Image.Ready
                }

                ThemedText {
                    anchors.centerIn: parent
                    text: {
                        let u = Quickshell.env("USER") || "U";
                        return u.charAt(0).toUpperCase();
                    }
                    customSize: Constants.sizeLg
                    font.bold: true
                    color: Theme.accent
                    visible: !facePreview.visible
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                ThemedText {
                    text: "Profile Picture"
                    customSize: Constants.sizeMd
                    font.weight: Font.Medium
                    color: Theme.fg
                }

                ThemedText {
                    text: facePreview.visible ? "Active on Lock Screen and login screen (~/.face)" : "No image set — showing monogram initial"
                    customSize: Constants.sizeSm
                    color: Theme.muted
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            ThemedButton {
                text: "Remove"
                textColor: Theme.muted
                visible: facePreview.visible
                onClicked: {
                    removeFaceProc.running = false;
                    removeFaceProc.running = true;
                }
            }

            ThemedButton {
                text: "Choose Image..."
                onClicked: {
                    pickFaceProc.running = false;
                    pickFaceProc.running = true;
                }
            }
        }
    }

    Process {
        id: pickFaceProc

        command: ["zenity", "--file-selection", "--title=Select Lock Screen Profile Picture", "--file-filter=Images | *.png *.jpg *.jpeg *.webp"]
        onExited: (code) => {
            if (code === 0) {
                let chosen = pickFaceOut.text.trim();
                if (chosen !== "") {
                    saveFaceProc.command = [
                        "sh", "-c",
                        "SRC=\"$1\"; HOME_DIR=\"$HOME\"; mkdir -p /var/tmp/sddm-theme; if command -v magick >/dev/null 2>&1; then magick \"$SRC\" -auto-orient -resize '512x512^' -gravity center -extent 512x512 \"$HOME_DIR/.face\" && cp -f \"$HOME_DIR/.face\" \"$HOME_DIR/.face.icon\" && cp -f \"$HOME_DIR/.face\" /var/tmp/sddm-theme/face.png; else cp -f \"$SRC\" \"$HOME_DIR/.face\" && cp -f \"$SRC\" \"$HOME_DIR/.face.icon\" && cp -f \"$SRC\" /var/tmp/sddm-theme/face.png; fi && chmod 644 \"$HOME_DIR/.face\" \"$HOME_DIR/.face.icon\" /var/tmp/sddm-theme/face.png 2>/dev/null || true",
                        "save-face",
                        chosen
                    ];
                    saveFaceProc.running = false;
                    saveFaceProc.running = true;
                }
            }
        }

        stdout: StdioCollector {
            id: pickFaceOut
        }
    }

    Process {
        id: saveFaceProc

        onExited: (code) => {
            if (code === 0)
                SettingsService.faceRevision += 1;

        }
    }

    Process {
        id: removeFaceProc

        command: ["sh", "-c", "rm -f \"$HOME/.face\" \"$HOME/.face.icon\" /var/tmp/sddm-theme/face.png"]
        onExited: () => {
            SettingsService.faceRevision += 1;
        }
    }

}
