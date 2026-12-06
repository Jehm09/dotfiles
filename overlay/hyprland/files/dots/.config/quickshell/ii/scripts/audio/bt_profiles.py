#!/usr/bin/env python3
"""Modos de los auriculares Bluetooth para Settings → Sound, con nombres que se entienden.

  list               tarjetas Bluetooth con sus modos (JSON)
  set CARD PROFILE   cambia el modo (pactl set-card-profile)

Los perfiles de PipeWire se llaman "a2dp-sink-sbc_xq" o "headset-head-unit-msbc": acá se traducen a
"Alta calidad (SBC-XQ)" / "Auricular con micrófono", con qué tan bien suena cada uno y cuál conviene.
"""
import json
import re
import subprocess
import sys

# Calidad de los códecs de música (A2DP), de mejor a peor.
A2DP_RANK = {"ldac": 6, "aptx_hd": 5, "aptx-hd": 5, "aptx": 4, "aac": 3, "sbc_xq": 3, "sbc-xq": 3, "opus": 3, "sbc": 1}


def out(**data):
    print(json.dumps(data, ensure_ascii=False), flush=True)


def codec_of(name, description):
    match = re.search(r"codec ([^)]+)\)", description)
    if match:
        return match.group(1).strip()
    return {"msbc": "mSBC", "cvsd": "CVSD"}.get(name.rsplit("-", 1)[-1], "")


def describe(name, description):
    """(etiqueta, explicación, calidad 0-6, usa micrófono) o None si no se muestra."""
    codec = codec_of(name, description)
    key = codec.lower().replace(" ", "_")
    if name == "off":
        return None
    if name.startswith("a2dp-duplex") or "duplex" in name:
        return (f"High quality with microphone ({codec})" if codec else "High quality with microphone",
                "Good sound and the headset microphone works. Only some headsets support it.", 4, True)
    if name.startswith("a2dp"):
        rank = A2DP_RANK.get(key, 2)
        quality = {6: "best", 5: "excellent", 4: "very good", 3: "good"}.get(rank, "basic")
        return (f"High quality audio ({codec})" if codec else "High quality audio",
                f"Music and videos sound {quality}. The headset microphone is off.", rank, False)
    if name.startswith("headset"):
        wide = key == "msbc" or "lc3" in key
        return (f"Headset with microphone ({codec})" if codec else "Headset with microphone",
                ("Calls: the microphone works, sound is phone quality (wideband, a bit better)."
                 if wide else "Calls: the microphone works, sound is phone quality (narrowband)."),
                1 if wide else 0, True)
    return (description, "", 0, False)


def cmd_list(_args):
    cards = json.loads(subprocess.run(["pactl", "-f", "json", "list", "cards"], capture_output=True,
                                      text=True, timeout=10, check=True).stdout)
    result = []
    for card in cards:
        if not card["name"].startswith("bluez_card."):
            continue
        modes = []
        for name, profile in card.get("profiles", {}).items():
            info = describe(name, profile.get("description", ""))
            if info is None or not profile.get("available", True):
                continue
            label, detail, quality, mic = info
            # En un empate de calidad decide la prioridad que le da PipeWire (la que elige solo).
            modes.append({"name": name, "label": label, "detail": detail, "quality": quality, "mic": mic,
                          "priority": profile.get("priority", 0)})
        if not modes:
            continue
        rank = lambda m: (m["quality"], m["priority"])
        best_music = max((m for m in modes if not m["mic"]), key=rank, default=None)
        best_mic = max((m for m in modes if m["mic"]), key=rank, default=None)
        for m in modes:
            m["recommended"] = m is best_music or m is best_mic
        modes.sort(key=lambda m: (m["mic"], -m["quality"], -m["priority"]))
        props = card.get("properties", {})
        result.append({
            "card": card["name"],
            "deviceId": str(props.get("object.id", card.get("index", ""))),
            "name": props.get("device.description", card["name"]),
            "active": card.get("active_profile", ""),
            "modes": modes,
        })
    out(ok=True, cards=result)


def cmd_set(args):
    subprocess.run(["pactl", "set-card-profile", args[0], args[1]], capture_output=True, text=True,
                   timeout=10, check=True)
    out(ok=True)


def main():
    commands = {"list": cmd_list, "set": cmd_set}
    if len(sys.argv) < 2 or sys.argv[1] not in commands or (sys.argv[1] == "set" and len(sys.argv) < 4):
        print(__doc__.strip(), file=sys.stderr)
        sys.exit(2)
    try:
        commands[sys.argv[1]](sys.argv[2:])
    except (subprocess.SubprocessError, OSError, json.JSONDecodeError) as e:
        out(ok=False, error=str(e)[:300])
        sys.exit(1)


if __name__ == "__main__":
    main()
