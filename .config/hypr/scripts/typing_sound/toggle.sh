#!/usr/bin/env bash
# typing_sound/toggle.sh — start/stop/toggle the typing sound daemon.
#
# Usage: toggle.sh [start|stop|toggle|status|restart]
#   No argument = toggle (used by SUPER + U).
set -euo pipefail
shopt -s inherit_errexit

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
DAEMON="$SCRIPT_DIR/typing_sound.py"

VENV="${HOME}/.local/share/typing-sound/venv"
PYTHON="$VENV/bin/python"
PACK_BASE="${HOME}/.config/typing-sound"
ACTIVE_PACK_FILE="${PACK_BASE}/active_pack"
PACK="${PACK_BASE}/audio_pack_1"
if [[ -f "$ACTIVE_PACK_FILE" ]]; then
	_sel=$(tr -d '\r\n' < "$ACTIVE_PACK_FILE")
	if [[ -n "$_sel" ]]; then
		if [[ "$_sel" == /* && -r "$_sel/config.json" ]]; then
			PACK="$_sel"
		elif [[ -r "${PACK_BASE}/${_sel}/config.json" ]]; then
			PACK="${PACK_BASE}/${_sel}"
		fi
	fi
fi

RUNDIR="${XDG_RUNTIME_DIR:-/tmp}/typing-sound"
PIDFILE="$RUNDIR/typing-sound.pid"
LOCKFILE="$RUNDIR/typing-sound.lock"
READYFILE="$RUNDIR/typing-sound.ready"

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
LOG="$STATE_DIR/typing-sound.log"

COMMAND=${1:-toggle}

log() {
	local ts
	ts=$(date '+%Y-%m-%d %H:%M:%S')
	printf '%s %s\n' "$ts" "$*" >>"$LOG"
}

starttime_of() {
	local pid=$1 stat
	[[ -r /proc/$pid/stat ]] || return 1
	stat=$(<"/proc/$pid/stat") || return 1
	# /proc/<pid>/stat field 22 (1-based). comm may contain spaces, so strip
	# everything up to the closing parenthesis of field 2 first.
	stat=${stat##*) }
	# shellcheck disable=SC2086
	set -- $stat
	printf '%s' "${20}"
}

write_pidfile() {
	local pid=$1 start
	start=$(starttime_of "$pid") || return 1
	printf '%s %s\n' "$pid" "$start" >"$PIDFILE"
}

# Exit 0 if the recorded daemon is alive and is really our process.
is_running() {
	[[ -f $PIDFILE ]] || return 1
	local pid start current
	read -r pid start <"$PIDFILE" || return 1
	[[ -n ${pid:-} && -n ${start:-} ]] || return 1
	[[ -d /proc/$pid ]] || return 1
	current=$(starttime_of "$pid") || return 1
	[[ $current == "$start" ]] || return 1
	# Match on the ready-file argument, not the script path: toggle.sh can be
	# invoked via ~/.config/hypr/... or the real Dot_Files/... path, and the
	# daemon keeps whichever form started it. The path check used to fail
	# across those forms and started duplicate daemons.
	tr '\0' '\n' <"/proc/$pid/cmdline" 2>/dev/null |
		grep -qxF -- "$READYFILE" || return 1
	return 0
}

# PID recorded by the daemon itself; authoritative even if setsid forked.
ready_pid() {
	local tag pid
	[[ -r $READYFILE ]] || return 1
	read -r tag pid _ <"$READYFILE" || return 1
	[[ $tag == ready && -n ${pid:-} ]] || return 1
	printf '%s' "$pid"
}

# Any process started by this feature (recorded or orphaned).
stray_pids() {
	pgrep -f -- "--ready-file $READYFILE" 2>/dev/null || true
}

# Enforce a single daemon: clean up orphans left by older buggy starts.
kill_strays() {
	local pids
	pids=$(stray_pids)
	[[ -n $pids ]] || return 0
	log "Stopping stray daemon(s): $(printf '%s ' $pids)"
	# shellcheck disable=SC2086
	kill -TERM $pids 2>/dev/null || true
	sleep 0.4
	# shellcheck disable=SC2086
	kill -KILL $pids 2>/dev/null || true
	return 0
}

running_pid() {
	read -r pid _ <"$PIDFILE"
	printf '%s' "$pid"
}

do_start() {
	if is_running; then
		return 0
	fi
	kill_strays
	local RUST_BIN="$HOME/.local/bin/typing-sound"
	if [[ ! -x $RUST_BIN && ! -x $PYTHON ]]; then
		log "ERROR: neither typing-sound binary ($RUST_BIN) nor venv ($VENV) found — run install.sh first."
		return 1
	fi
	if [[ ! -r $PACK/config.json ]]; then
		log "ERROR: sound pack missing at $PACK — run setup.sh first."
		return 1
	fi

	rm -f -- "$READYFILE"
	log "Starting typing sound daemon"
	if [[ -x $RUST_BIN ]]; then
		setsid nohup "$RUST_BIN" --ready-file "$READYFILE" "$PACK" \
			>>"$LOG" 2>&1 </dev/null 9>&- &
	else
		setsid nohup "$PYTHON" -B "$DAEMON" --ready-file "$READYFILE" "$PACK" \
			>>"$LOG" 2>&1 </dev/null 9>&- &
	fi
	local launcher=$!

	local attempt pid
	for attempt in $(seq 1 50); do
		if [[ -f $READYFILE ]]; then
			pid=$(ready_pid) || pid=""
			if [[ -z $pid ]]; then
				log "ERROR: malformed ready file $READYFILE"
				return 1
			fi
			if write_pidfile "$pid"; then
				log "Started (pid $pid)"
				return 0
			fi
			log "ERROR: could not record pid $pid"
			return 1
		fi
		if [[ $attempt -ge 5 ]] && ! kill -0 "$launcher" 2>/dev/null; then
			# setsid may fork, so a dead launcher does not always mean a dead
			# daemon. Only fail if no daemon with our ready path is alive.
			if [[ -z $(stray_pids) ]]; then
				log "ERROR: daemon exited during startup; see $LOG"
				rm -f -- "$PIDFILE" "$READYFILE"
				return 1
			fi
		fi
		sleep 0.1
	done

	log "ERROR: daemon did not become ready within 5s"
	kill_strays
	rm -f -- "$PIDFILE" "$READYFILE"
	return 1
}

do_stop() {
	if ! is_running; then
		rm -f -- "$PIDFILE" "$READYFILE"
		kill_strays
		return 0
	fi

	local pid
	pid=$(running_pid)
	log "Stopping typing sound daemon (pid $pid)"
	kill -TERM "$pid" 2>/dev/null || true

	local attempt
	for attempt in $(seq 1 30); do
		if ! kill -0 "$pid" 2>/dev/null; then
			break
		fi
		sleep 0.1
	done
	if kill -0 "$pid" 2>/dev/null; then
		log "Daemon $pid ignored SIGTERM; sending SIGKILL"
		kill -KILL "$pid" 2>/dev/null || true
	fi

	rm -f -- "$PIDFILE" "$READYFILE"
	kill_strays
	return 0
}

do_status() {
	if is_running; then
		printf 'typing-sound: running (pid %s)\n' "$(running_pid)"
		return 0
	fi
	printf 'typing-sound: stopped\n'
	return 1
}

main() {
	mkdir -p -- "$RUNDIR" "$STATE_DIR"
	exec 9>"$LOCKFILE"
	if ! flock -w 10 9; then
		printf '%s: another toggle is in progress\n' "${0##*/}" >&2
		return 1
	fi

	case $COMMAND in
	start) do_start ;;
	autostart)
		_auto_file="${PACK_BASE}/autostart"
		if [[ -f "$_auto_file" ]] && grep -qiE '^(0|false|off|disabled)$' "$_auto_file"; then
			log "Autostart disabled by preference"
			return 0
		fi
		do_start
		;;
	stop) do_stop ;;
	toggle)
		if is_running; then
			do_stop
		else
			do_start
		fi
		;;
	status) do_status ;;
	restart)
		do_stop
		do_start
		;;
	-h | --help)
		printf 'Usage: %s [start|stop|toggle|status|restart]\n' "${0##*/}"
		;;
	*)
		printf 'Unknown command: %s\n' "$COMMAND" >&2
		return 1
		;;
	esac
}

main
