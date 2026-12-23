import QtQuick
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Services
pragma Singleton

QtObject {
    id: root

    property string currentWallpaper: ""
    property string currentWallpaperPath: ""
    property string transitionType: HyprlandService.wpTransitionType
    property int transitionStep: HyprlandService.wpTransitionStep
    property string transitionPos: HyprlandService.wpTransitionPos
    property int transitionFps: HyprlandService.wpTransitionFps
    property int transitionAngle: HyprlandService.wpTransitionAngle
    property string resizeMode: HyprlandService.wpResizeMode
    property string cropGravity: HyprlandService.wpCropGravity
    property bool enableTransitions: HyprlandService.wpEnableTransitions
    property bool autoShuffle: HyprlandService.wpAutoShuffle
    property int shuffleInterval: HyprlandService.wpShuffleInterval
    property Process wallpaperApplyProc
    property Process wallpaperSaveProc
    property Process wallpaperLoader
    property Process randomWallpaperProc
    property Timer shuffleTimer

    function applyWallpaperWithSync(wallpaperName, rawPath) {
        currentWallpaper = wallpaperName;
        currentWallpaperPath = rawPath;
        saveCurrentWallpaper(wallpaperName, rawPath);
        applyWallpaper(rawPath);
    }

    function reapplyCurrentWallpaper() {
        let p = currentWallpaperPath;
        if (p && !p.startsWith("/"))
            p = Quickshell.env("HOME") + "/Pictures/Wallpapers/" + p;
        else if (!p && currentWallpaper)
            p = currentWallpaper.startsWith("/") ? currentWallpaper : (Quickshell.env("HOME") + "/Pictures/Wallpapers/" + currentWallpaper);
        if (p)
            applyWallpaperInstant(p);

    }

    function applyWallpaperInstant(rawPath) {
        wallpaperApplyProc.running = false;
        let rMode = HyprlandService.wpResizeMode || "crop";
        let gravity = HyprlandService.wpCropGravity || "center";
        let cmd = [Quickshell.shellDir + "/Scripts/apply_wallpaper.sh", rawPath, "--resize", rMode];
        if (rMode === "crop")
            cmd.push("--crop-gravity", gravity);

        cmd.push("--transition-type", "none");
        wallpaperApplyProc.command = cmd;
        wallpaperApplyProc.startDetached();
    }

    function applyWallpaper(rawPath) {
        wallpaperApplyProc.running = false;
        let rMode = HyprlandService.wpResizeMode || "crop";
        let gravity = HyprlandService.wpCropGravity || "center";
        let cmd = [Quickshell.shellDir + "/Scripts/apply_wallpaper.sh", rawPath, "--resize", rMode];
        if (rMode === "crop")
            cmd.push("--crop-gravity", gravity);

        if (enableTransitions && SystemInfoService.powerProfile !== "power-saver") {
            cmd.push("--transition-type", transitionType, "--transition-pos", transitionPos, "--transition-step", String(transitionStep), "--transition-fps", String(transitionFps));
            if (transitionType === "wipe" || transitionType === "wave")
                cmd.push("--transition-angle", String(transitionAngle));

            wallpaperApplyProc.command = cmd;
        } else {
            cmd.push("--transition-type", "none");
            wallpaperApplyProc.command = cmd;
        }
        wallpaperApplyProc.startDetached();
    }

    function saveCurrentWallpaper(wallName, rawPath) {
        wallpaperSaveProc.running = false;
        let cacheVal = (rawPath && rawPath.startsWith("/")) ? rawPath : wallName;
        // The wallpaper path is passed as a positional argument and written with
        // printf, so quotes, newlines or shell metacharacters in a file name can
        // never break the command or inject code.
        // The SDDM cache is only written when the sddm component is enabled.
        wallpaperSaveProc.command = ["sh", "-c", "mkdir -p \"$HOME/.cache/quickshell\" && printf '%s' \"$1\" > \"$HOME/.cache/quickshell/current_wallpaper\" && if ! grep -qxF sddm \"$HOME/.config/desktop-shell/preferences.conf\" 2>/dev/null; then mkdir -p /var/tmp/sddm-theme && printf '%s' \"$2\" > /var/tmp/sddm-theme/current_wallpaper; fi && python3 \"$3\" 2>/dev/null || true", "shell-wallpaper", cacheVal, wallName, Quickshell.shellDir + "/Scripts/theme/apply_theme.py"];
        wallpaperSaveProc.startDetached();
    }

    function shuffle() {
        randomWallpaperProc.running = false;
        randomWallpaperProc.running = true;
    }

    Component.onCompleted: {
        wallpaperLoader.running = true;
    }

    shuffleTimer: Timer {
        interval: root.shuffleInterval * 60000
        running: root.autoShuffle
        repeat: true
        onTriggered: root.shuffle()
    }

    wallpaperApplyProc: Process {
    }

    wallpaperSaveProc: Process {
    }

    randomWallpaperProc: Process {
        command: ["python3", "-c", "import json, os, random; sf=os.path.expanduser('~/.config/hypr/wallpaper_sources.json'); srcs=json.load(open(sf)) if os.path.exists(sf) else ['~/Pictures/Wallpapers']; exts=('.jpg','.jpeg','.png','.webp','.gif','.mp4','.webm','.mkv','.mov','.m4v'); imgs=[];\nfor s in srcs:\n d=os.path.normpath(os.path.expanduser(str(s).strip()))\n if not os.path.isdir(d): continue\n for r,_,fs in os.walk(d):\n  if '.git' in r: continue\n  for f in fs:\n   if f.lower().endswith(exts): imgs.append(os.path.join(r,f))\nif imgs: print(random.choice(imgs))"]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                let path = randomWallOutput.text.trim();
                if (path) {
                    let parts = path.split('/');
                    let wallName = parts[parts.length - 1];
                    root.applyWallpaperWithSync(wallName, path);
                }
            }
        }

        stdout: StdioCollector {
            id: randomWallOutput
        }

    }

    wallpaperLoader: Process {
        command: ["python3", "-c", "import os, subprocess, json\np=''\ntry:\n subprocess.check_call(['pgrep','-x','mpvpaper'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)\n cf=os.path.expanduser('~/.cache/quickshell/current_wallpaper')\n if os.path.isfile(cf):\n  cand=open(cf).read().strip()\n  if os.path.isfile(cand): p=cand\nexcept Exception: pass\nif not p:\n try:\n  out=subprocess.check_output(['awww','query'], stderr=subprocess.DEVNULL, text=True)\n  for line in out.splitlines():\n   if 'image:' in line:\n    cand=line.split('image:',1)[1].strip()\n    if os.path.isfile(cand) and not cand.endswith('live_thumb.jpg'): p=cand; break\n except Exception: pass\nif not p:\n cf=os.path.expanduser('~/.cache/quickshell/current_wallpaper')\n if os.path.isfile(cf):\n  name=open(cf).read().strip()\n  if os.path.isfile(name): p=name\n  elif name:\n   sf=os.path.expanduser('~/.config/hypr/wallpaper_sources.json')\n   srcs=json.load(open(sf)) if os.path.isfile(sf) else ['~/Pictures/Wallpapers']\n   for s in srcs:\n    d=os.path.normpath(os.path.expanduser(str(s).strip()))\n    for r,_,fs in os.walk(d):\n     if name in fs: p=os.path.join(r,name); break\n    if p: break\nif p: print(p)"]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                let fullPath = wallpaperLoaderOutput.text.trim();
                if (fullPath) {
                    let parts = fullPath.split('/');
                    root.currentWallpaper = parts[parts.length - 1];
                    root.currentWallpaperPath = fullPath;
                }
            }
        }

        stdout: StdioCollector {
            id: wallpaperLoaderOutput
        }

    }

}
