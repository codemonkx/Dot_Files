#!/usr/bin/env bash
# typing_sound/setup.sh — one-time, idempotent environment setup.
#
# Creates the Python venv, installs evdev + pygame-ce, and downloads the
# Dusky WayClick soundpack collection (default pack: audio_pack_1).
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
VENV="${HOME}/.local/share/typing-sound/venv"
PACK_ROOT="${HOME}/.config/typing-sound"
PACK="${PACK_ROOT}/audio_pack_1"
ZIP_URL="https://github.com/dusklinux/wayclick_soundpacks/archive/refs/heads/main.zip"

info() { printf '[setup] %s\n' "$*"; }
fail() {
	printf '[setup] ERROR: %s\n' "$*" >&2
	exit 1
}

cleanup() {
	[[ -n ${TMPDIR_SETUP:-} ]] && rm -rf -- "$TMPDIR_SETUP"
}
trap cleanup EXIT

for dep in uv curl unzip; do
	command -v "$dep" >/dev/null 2>&1 || fail "missing dependency: $dep"
done

info "Creating venv at $VENV"
mkdir -p -- "$(dirname -- "$VENV")"
if [[ ! -x $VENV/bin/python ]]; then
	uv venv --python ">=3.14" "$VENV" || fail "uv venv failed"
fi

info "Installing Python packages (evdev, pygame-ce)"
uv pip install --python "$VENV/bin/python" --upgrade evdev pygame-ce ||
	fail "package installation failed"

if [[ -r $PACK/config.json ]]; then
	info "Sound pack already present at $PACK (leaving it untouched)"
else
	info "Downloading soundpacks (~30 MB)"
	TMPDIR_SETUP=$(mktemp -d)
	curl -fL --retry 3 --retry-delay 5 --connect-timeout 30 \
		-o "$TMPDIR_SETUP/packs.zip" "$ZIP_URL" || fail "download failed"
	unzip -tq "$TMPDIR_SETUP/packs.zip" >/dev/null || fail "downloaded archive is corrupt"
	unzip -qo "$TMPDIR_SETUP/packs.zip" -d "$TMPDIR_SETUP/extract" ||
		fail "extraction failed"

	local_src=$(find "$TMPDIR_SETUP/extract" -maxdepth 2 -type d -name audio_pack_1 | head -n 1)
	[[ -n $local_src ]] || fail "audio_pack_1 not found in archive"
	mkdir -p -- "$PACK"
	cp -a -- "$local_src/." "$PACK/"
	[[ -r $PACK/config.json ]] || fail "sound pack is missing config.json"
	info "Installed sound pack: $PACK"
fi

if ! id -nG | tr ' ' '\n' | grep -qx input; then
	info "WARNING: you are not in the 'input' group."
	info "Run: sudo usermod -aG input $USER   then log out and back in."
fi

info "Done. Toggle with: $SCRIPT_DIR/toggle.sh toggle"
