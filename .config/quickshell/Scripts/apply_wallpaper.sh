#!/usr/bin/env bash
set -euo pipefail

CACHE_DIR="$HOME/.cache/quickshell"
CUR_FILE="$CACHE_DIR/current_wallpaper"
LIVE_THUMB="$CACHE_DIR/live_thumb.jpg"

is_video() {
    case "${1,,}" in
        *.mp4|*.webm|*.mkv|*.mov|*.m4v) return 0 ;;
        *) return 1 ;;
    esac
}

if [[ "${1:-}" == "--restore" ]]; then
    if [[ -f "$CUR_FILE" ]]; then
        saved="$(<"$CUR_FILE")"
        if [[ -n "$saved" && -f "$saved" ]] && is_video "$saved"; then
            if command -v mpvpaper >/dev/null 2>&1; then
                pkill -x mpvpaper 2>/dev/null || true
                mpvpaper -f -o "no-audio loop --hwdec=auto --panscan=1.0" "*" "$saved" >/dev/null 2>&1 || true
            fi
        fi
    fi
    exit 0
fi

RAW_PATH="${1:-}"
if [[ -z "$RAW_PATH" || ! -f "$RAW_PATH" ]]; then
    exit 1
fi
shift || true

mkdir -p "$CACHE_DIR"

if is_video "$RAW_PATH"; then
    if ! command -v mpvpaper >/dev/null 2>&1; then
        notify-send -u normal "Live Wallpaper" "Install mpvpaper first: sudo pacman -S mpvpaper" 2>/dev/null || true
        exit 1
    fi

    # Extract a frame for awww fallback, matugen/theme sync, and lockscreen
    if command -v ffmpeg >/dev/null 2>&1; then
        ffmpeg -y -loglevel error -ss 00:00:01 -i "$RAW_PATH" -vframes 1 -q:v 2 "$LIVE_THUMB" 2>/dev/null \
            || ffmpeg -y -loglevel error -i "$RAW_PATH" -vframes 1 -q:v 2 "$LIVE_THUMB" 2>/dev/null || true
    fi

    if [[ -f "$LIVE_THUMB" ]] && command -v awww >/dev/null 2>&1; then
        awww img "$LIVE_THUMB" "$@" >/dev/null 2>&1 || true
    fi

    pkill -x mpvpaper 2>/dev/null || true
    sleep 0.05
    mpvpaper -f -o "no-audio loop --hwdec=auto --panscan=1.0" "*" "$RAW_PATH" >/dev/null 2>&1
else
    pkill -x mpvpaper 2>/dev/null || true
    if command -v awww >/dev/null 2>&1; then
        awww img "$RAW_PATH" "$@"
    fi
fi
