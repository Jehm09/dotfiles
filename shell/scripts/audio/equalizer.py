#!/usr/bin/env python3
"""Ecualizador de 10 bandas para Settings → Sound, sin EasyEffects.

Un filter-chain de PipeWire (biquads integrados) corre como un proceso aparte y liviano
(shell-equalizer.service, `pipewire -c`) y se marca como "smart filter": WirePlumber lo inserta solo
delante del dispositivo de salida predeterminado, y lo sigue si se cambia de dispositivo. Encender o
apagar = iniciar o parar ese servicio (sin reiniciar PipeWire ni cortar el audio); las bandas se cambian
en vivo con pw-cli y se guardan en el .conf para el próximo arranque.

  status                          estado (JSON): encendido, preset, ganancias, presets
  set GAIN×10 [--preset NOMBRE]   ganancias en dB (-12..12)
  enable | disable
"""
import json
import os
import subprocess
import sys

HOME = os.path.expanduser("~")
CONFIG = os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config")
STATE = os.environ.get("XDG_STATE_HOME") or os.path.join(HOME, ".local", "state")
STATE_FILE = os.path.join(STATE, "quickshell", "user", "equalizer.json")
CONF_FILE = os.path.join(CONFIG, "pipewire", "shell-equalizer.conf")
UNIT_NAME = "shell-equalizer.service"
UNIT_FILE = os.path.join(CONFIG, "systemd", "user", UNIT_NAME)
NODE_NAME = "effect_input.shell_equalizer"

FREQS = [31, 63, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
LIMIT = 12.0
PRESETS = {
    "Flat": [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    "Bass": [6, 5, 4, 2, 0, 0, 0, 0, 0, 0],
    "Treble": [0, 0, 0, 0, 0, 1, 2, 4, 5, 6],
    "Vocal": [-2, -2, -1, 1, 3, 4, 3, 1, 0, -1],
    "Pop": [-1, 1, 3, 4, 3, 0, -1, -1, 1, 2],
    "Rock": [4, 3, 2, 0, -1, -1, 1, 3, 4, 4],
    "Jazz": [3, 2, 1, 2, -1, -1, 0, 1, 2, 3],
    "Classical": [4, 3, 2, 1, -1, -1, 0, 2, 3, 4],
}

UNIT = f"""[Unit]
Description=Shell equalizer (PipeWire filter-chain, Settings → Sound)
After=pipewire.service
BindsTo=pipewire.service

[Service]
ExecStart=/usr/bin/pipewire -c {CONF_FILE}
Restart=on-failure

[Install]
WantedBy=pipewire.service
"""


def out(**data):
    print(json.dumps(data), flush=True)


def load_state():
    try:
        with open(STATE_FILE) as f:
            state = json.load(f)
        gains = [float(g) for g in state.get("gains", [])][:len(FREQS)]
        if len(gains) == len(FREQS):
            return {"gains": gains, "preset": state.get("preset", "Custom")}
    except (OSError, ValueError, json.JSONDecodeError):
        pass
    return {"gains": [0.0] * len(FREQS), "preset": "Flat"}


def save_state(state):
    os.makedirs(os.path.dirname(STATE_FILE), exist_ok=True)
    with open(STATE_FILE, "w") as f:
        json.dump(state, f)


def preamp(gains):
    """Baja el volumen tanto como el refuerzo más alto, para que las bandas subidas no saturen."""
    return 10 ** (-max(0.0, max(gains)) / 20)


def band_node(index, gain):
    label = "bq_lowshelf" if index == 0 else "bq_highshelf" if index == len(FREQS) - 1 else "bq_peaking"
    q = 0.7 if label != "bq_peaking" else 1.41
    return f'{{ type = builtin name = band{index + 1} label = {label} control = {{ "Freq" = {FREQS[index]} "Q" = {q} "Gain" = {gain:.2f} }} }}'


def write_conf(gains):
    nodes = [f'{{ type = builtin name = preamp label = linear control = {{ "Mult" = {preamp(gains):.5f} "Add" = 0.0 }} }}']
    nodes += [band_node(i, g) for i, g in enumerate(gains)]
    links = [f'{{ output = "preamp:Out" input = "band1:In" }}']
    links += [f'{{ output = "band{i}:Out" input = "band{i + 1}:In" }}' for i in range(1, len(FREQS))]
    conf = f"""# Generado por scripts/audio/equalizer.py (Settings → Sound). No editar: se reescribe al mover las bandas.
context.properties = {{ log.level = 0 }}
context.spa-libs = {{ audio.convert.* = audioconvert/libspa-audioconvert support.* = support/libspa-support }}
context.modules = [
  {{ name = libpipewire-module-rt args = {{ nice.level = -11 }} flags = [ ifexists nofail ] }}
  {{ name = libpipewire-module-protocol-native }}
  {{ name = libpipewire-module-client-node }}
  {{ name = libpipewire-module-adapter }}
  {{ name = libpipewire-module-filter-chain
    args = {{
      node.description = "Equalizer"
      media.name = "Equalizer"
      filter.graph = {{
        nodes = [
          {(chr(10) + '          ').join(nodes)}
        ]
        links = [
          {(chr(10) + '          ').join(links)}
        ]
      }}
      audio.channels = 2
      audio.position = [ FL FR ]
      capture.props = {{
        node.name = "{NODE_NAME}"
        media.class = Audio/Sink
        filter.smart = true
        filter.smart.name = "shell-equalizer"
      }}
      playback.props = {{
        node.name = "effect_output.shell_equalizer"
        node.passive = true
      }}
    }}
  }}
]
"""
    os.makedirs(os.path.dirname(CONF_FILE), exist_ok=True)
    with open(CONF_FILE, "w") as f:
        f.write(conf)


def running():
    return subprocess.run(["systemctl", "--user", "is-active", "--quiet", UNIT_NAME]).returncode == 0


def node_id():
    try:
        objects = json.loads(subprocess.run(["pw-dump"], capture_output=True, text=True, timeout=5).stdout)
    except (subprocess.SubprocessError, json.JSONDecodeError):
        return None
    for obj in objects:
        if ((obj.get("info") or {}).get("props") or {}).get("node.name") == NODE_NAME:
            return obj["id"]
    return None


def apply_live(gains):
    nid = node_id()
    if nid is None:
        return False
    params = [f'"preamp:Mult" {preamp(gains):.5f}'] + [f'"band{i + 1}:Gain" {g:.2f}' for i, g in enumerate(gains)]
    subprocess.run(["pw-cli", "set-param", str(nid), "Props", "{ params = [ " + " ".join(params) + " ] }"],
                   capture_output=True, timeout=5)
    return True


def cmd_status(_args):
    state = load_state()
    out(ok=True, enabled=running(), gains=state["gains"], preset=state["preset"], freqs=FREQS,
        presets=PRESETS, limit=LIMIT)


def cmd_set(args):
    preset = "Custom"
    if "--preset" in args:
        i = args.index("--preset")
        preset = args[i + 1]
        args = args[:i] + args[i + 2:]
    gains = [max(-LIMIT, min(LIMIT, float(g))) for g in args[:len(FREQS)]]
    if len(gains) != len(FREQS):
        raise ValueError(f"need {len(FREQS)} gains")
    save_state({"gains": gains, "preset": preset})
    write_conf(gains)
    if running():
        apply_live(gains)
    out(ok=True)


def cmd_enable(_args):
    write_conf(load_state()["gains"])
    os.makedirs(os.path.dirname(UNIT_FILE), exist_ok=True)
    with open(UNIT_FILE, "w") as f:
        f.write(UNIT)
    subprocess.run(["systemctl", "--user", "daemon-reload"], check=True)
    subprocess.run(["systemctl", "--user", "enable", "--now", UNIT_NAME], check=True, capture_output=True)
    out(ok=True)


def cmd_disable(_args):
    subprocess.run(["systemctl", "--user", "disable", "--now", UNIT_NAME], capture_output=True)
    out(ok=True)


def main():
    commands = {"status": cmd_status, "set": cmd_set, "enable": cmd_enable, "disable": cmd_disable}
    if len(sys.argv) < 2 or sys.argv[1] not in commands:
        print(__doc__.strip(), file=sys.stderr)
        sys.exit(2)
    try:
        commands[sys.argv[1]](sys.argv[2:])
    except (ValueError, subprocess.SubprocessError, OSError) as e:
        out(ok=False, error=str(e)[:300])
        sys.exit(1)


if __name__ == "__main__":
    main()
