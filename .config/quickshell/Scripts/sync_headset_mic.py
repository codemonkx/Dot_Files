#!/usr/bin/env python3
"""Auto-switch analog mic port between headset-mic and internal-mic on jack plug/unplug."""

import json
import os
import subprocess
import sys


STATE_FILE = f"/tmp/qs_last_sink_ports_{os.getuid()}.json"


def pactl_json(kind: str):
    out = subprocess.check_output(["pactl", "-f", "json", "list", kind], text=True)
    return json.loads(out)


def load_state() -> dict:
    try:
        with open(STATE_FILE, "r") as f:
            data = json.load(f)
            return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def save_state(state: dict) -> None:
    try:
        with open(STATE_FILE, "w") as f:
            json.dump(state, f)
    except Exception:
        pass


def main() -> int:
    try:
        sinks = pactl_json("sinks")
        sources = pactl_json("sources")
    except Exception:
        return 0

    prev_state = load_state()
    next_state = dict(prev_state)
    initial_run = "--init" in sys.argv

    # Index non-monitor sources by ALSA card id (fallback to name prefix)
    sources_by_card = {}
    for src in sources:
        name = src.get("name", "")
        if not name or name.endswith(".monitor"):
            continue
        props = src.get("properties") or {}
        card_key = str(props.get("alsa.card", "") or name.rsplit(".", 1)[0])
        sources_by_card[card_key] = src

    for sink in sinks:
        sink_name = sink.get("name", "")
        if not sink_name:
            continue
        port_names = {p.get("name") for p in (sink.get("ports") or []) if p.get("name")}
        if "analog-output-headphones" not in port_names or "analog-output-speaker" not in port_names:
            continue

        active_out = sink.get("active_port") or ""
        last_out = prev_state.get(sink_name, "")
        next_state[sink_name] = active_out

        # Only act on an actual plug/unplug transition (or initial startup sync)
        if not initial_run and active_out == last_out:
            continue

        props = sink.get("properties") or {}
        card_key = str(props.get("alsa.card", "") or sink_name.rsplit(".", 1)[0])
        src = sources_by_card.get(card_key)
        if not src:
            continue

        src_name = src.get("name", "")
        src_ports = {p.get("name"): p for p in (src.get("ports") or []) if p.get("name")}
        active_in = src.get("active_port") or ""

        if active_out == "analog-output-headphones" and "analog-input-headset-mic" in src_ports:
            avail = src_ports["analog-input-headset-mic"].get("availability", "")
            if avail != "not available" and active_in != "analog-input-headset-mic":
                subprocess.run(["pactl", "set-source-port", src_name, "analog-input-headset-mic"], check=False)
        elif active_out == "analog-output-speaker" and "analog-input-internal-mic" in src_ports:
            avail = src_ports["analog-input-internal-mic"].get("availability", "")
            if avail != "not available" and active_in != "analog-input-internal-mic":
                subprocess.run(["pactl", "set-source-port", src_name, "analog-input-internal-mic"], check=False)

    save_state(next_state)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
