#!/usr/bin/env python3
"""Supresión de ruido del micrófono (RNNoise) para Settings → Sound.

Igual que el ecualizador: un filter-chain de PipeWire corre aparte (shell-noise-suppression.service,
`pipewire -c`) y se marca como "smart filter", así WirePlumber lo pone delante del micrófono
predeterminado y lo sigue si se cambia. Encender o apagar = iniciar o parar ese servicio.
Necesita el paquete noise-suppression-for-voice (el plugin LADSPA de RNNoise).

  status            estado (JSON): disponible, encendido
  enable | disable
"""
import json
import os
import subprocess
import sys

HOME = os.path.expanduser("~")
CONFIG = os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config")
CONF_FILE = os.path.join(CONFIG, "pipewire", "shell-noise-suppression.conf")
UNIT_NAME = "shell-noise-suppression.service"
UNIT_FILE = os.path.join(CONFIG, "systemd", "user", UNIT_NAME)
PLUGIN = "/usr/lib/ladspa/librnnoise_ladspa.so"
PACKAGE = "noise-suppression-for-voice"

UNIT = f"""[Unit]
Description=Shell noise suppression (PipeWire filter-chain + RNNoise, Settings → Sound)
After=pipewire.service
BindsTo=pipewire.service

[Service]
ExecStart=/usr/bin/pipewire -c {CONF_FILE}
Restart=on-failure

[Install]
WantedBy=pipewire.service
"""

# Mono: la voz no necesita estéreo y RNNoise cuesta la mitad
CONF = f"""# Generado por scripts/audio/noise_suppression.py (Settings → Sound). No editar.
context.properties = {{ log.level = 0 }}
context.spa-libs = {{ audio.convert.* = audioconvert/libspa-audioconvert support.* = support/libspa-support }}
context.modules = [
  {{ name = libpipewire-module-rt args = {{ nice.level = -11 }} flags = [ ifexists nofail ] }}
  {{ name = libpipewire-module-protocol-native }}
  {{ name = libpipewire-module-client-node }}
  {{ name = libpipewire-module-adapter }}
  {{ name = libpipewire-module-filter-chain
    args = {{
      node.description = "Noise suppression"
      media.name = "Noise suppression"
      filter.graph = {{
        nodes = [
          {{ type = ladspa name = rnnoise plugin = "{PLUGIN}" label = noise_suppressor_mono control = {{ "VAD Threshold (%)" = 50.0 }} }}
        ]
      }}
      audio.channels = 1
      audio.position = [ MONO ]
      capture.props = {{
        node.name = "effect_input.shell_noise_suppression"
        node.passive = true
      }}
      playback.props = {{
        node.name = "effect_output.shell_noise_suppression"
        media.class = Audio/Source
        filter.smart = true
        filter.smart.name = "shell-noise-suppression"
      }}
    }}
  }}
]
"""


def out(**data):
    print(json.dumps(data), flush=True)


def running():
    return subprocess.run(["systemctl", "--user", "is-active", "--quiet", UNIT_NAME]).returncode == 0


def cmd_status():
    out(ok=True, available=os.path.exists(PLUGIN), enabled=running(), package=PACKAGE)


def cmd_enable():
    if not os.path.exists(PLUGIN):
        raise OSError(f"Install {PACKAGE} first")
    os.makedirs(os.path.dirname(CONF_FILE), exist_ok=True)
    with open(CONF_FILE, "w") as f:
        f.write(CONF)
    os.makedirs(os.path.dirname(UNIT_FILE), exist_ok=True)
    with open(UNIT_FILE, "w") as f:
        f.write(UNIT)
    subprocess.run(["systemctl", "--user", "daemon-reload"], check=True)
    subprocess.run(["systemctl", "--user", "enable", "--now", UNIT_NAME], check=True, capture_output=True)
    out(ok=True)


def cmd_disable():
    subprocess.run(["systemctl", "--user", "disable", "--now", UNIT_NAME], capture_output=True)
    out(ok=True)


def main():
    commands = {"status": cmd_status, "enable": cmd_enable, "disable": cmd_disable}
    if len(sys.argv) < 2 or sys.argv[1] not in commands:
        print(__doc__.strip(), file=sys.stderr)
        sys.exit(2)
    try:
        commands[sys.argv[1]]()
    except (subprocess.SubprocessError, OSError) as e:
        out(ok=False, error=str(e)[:300])
        sys.exit(1)


if __name__ == "__main__":
    main()
