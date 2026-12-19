#!/usr/bin/env bash

CONFIG_FILE="$HOME/.config/settings/quickshell/config.json"
JSON_PATH=".screenRecord.savePath"

CUSTOM_PATH=$(jq -r "$JSON_PATH" "$CONFIG_FILE" 2>/dev/null)

RECORDING_DIR=""

if [[ -n "$CUSTOM_PATH" ]]; then
    RECORDING_DIR="$CUSTOM_PATH"
else
    RECORDING_DIR="$HOME/Videos" # Use default path
fi

# Audio de todas las grabaciones: lo elige el panel Recorder (SUPER+G) en screenRecord.audio.
#   none = sin audio · system = sonido del PC · mic = micrófono · both = PC + micrófono
# --sound se sigue aceptando (lo pasan los atajos viejos) pero ya no decide nada.
AUDIO_MODE=$(jq -r '.screenRecord.audio // "system"' "$CONFIG_FILE" 2>/dev/null)
MIX_SINK="recorder_mix"
MIX_MODULES=()

getdate() {
    date '+%Y-%m-%d_%H.%M.%S'
}
getactivemonitor() {
    hyprctl monitors -j | jq -r '.[] | select(.focused == true) | .name'
}

# Módulos de una mezcla que quedó de una corrida que murió sin limpiar.
unload_stale_mix() {
    pactl list short modules | awk -v s="$MIX_SINK" '$0 ~ ("sink_name=" s "( |$)") || $0 ~ ("sink=" s "( |$)") {print $1}' \
        | xargs -r -n1 pactl unload-module
}

# wf-recorder graba un solo dispositivo: para PC + micrófono se arma un sink virtual con los dos
# metidos por loopback y se graba su monitor. Se desarma al terminar (trap EXIT).
setup_mix() {
    local sink source
    sink="$(pactl get-default-sink)"
    source="$(pactl get-default-source)"
    unload_stale_mix
    MIX_MODULES+=("$(pactl load-module module-null-sink sink_name="$MIX_SINK" sink_properties=device.description=Recorder-mix)")
    # Que el sink nuevo no pase a ser el predeterminado y se lleve el sonido de los parlantes.
    pactl set-default-sink "$sink"
    MIX_MODULES+=("$(pactl load-module module-loopback source="$sink.monitor" sink="$MIX_SINK" latency_msec=30)")
    MIX_MODULES+=("$(pactl load-module module-loopback source="$source" sink="$MIX_SINK" latency_msec=30)")
}

cleanup_mix() {
    local m
    for m in "${MIX_MODULES[@]}"; do
        [[ -n "$m" ]] && pactl unload-module "$m" 2>/dev/null
    done
}

# Argumentos de audio para wf-recorder según AUDIO_MODE (vacío = sin audio).
WF_AUDIO=()
resolve_audio() {
    case "$AUDIO_MODE" in
        none) ;;
        mic)  WF_AUDIO=(--audio="$(pactl get-default-source)") ;;
        both) setup_mix; WF_AUDIO=(--audio="$MIX_SINK.monitor") ;;
        *)    WF_AUDIO=(--audio="$(pactl get-default-sink).monitor") ;;
    esac
}

# Avisa al shell (services/Recorder.qml) que cambió el estado. Por Hyprland (~3 ms), no con `qs ipc` (~50 ms).
notify_bar() {
    hyprctl dispatch 'hl.dsp.global("quickshell:recorderRefresh")' >/dev/null 2>&1 &
}
# wf-recorder corre en primer plano: al terminar (detenido por cualquier vía) se desarma la
# mezcla de audio y se avisa otra vez.
trap 'cleanup_mix; notify_bar' EXIT
# Y medio segundo después de arrancar, cuando el proceso ya existe.
( sleep 0.5; notify_bar ) &

mkdir -p "$RECORDING_DIR"
cd "$RECORDING_DIR" || exit

# parse --region <value> without modifying $@ so other flags like --fullscreen still work
ARGS=("$@")
MANUAL_REGION=""
FULLSCREEN_FLAG=0
for ((i=0;i<${#ARGS[@]};i++)); do
    if [[ "${ARGS[i]}" == "--region" ]]; then
        if (( i+1 < ${#ARGS[@]} )); then
            MANUAL_REGION="${ARGS[i+1]}"
        else
            notify-send "Recording cancelled" "No region specified for --region" -a 'Recorder' & disown
            exit 1
        fi
    elif [[ "${ARGS[i]}" == "--fullscreen" ]]; then
        FULLSCREEN_FLAG=1
    fi
done

if pgrep wf-recorder > /dev/null; then
    notify-send "Recording Stopped" "Stopped" -a 'Recorder' &
    pkill -INT wf-recorder &
else
    if [[ $FULLSCREEN_FLAG -eq 1 ]]; then
        TARGET=(-o "$(getactivemonitor)")
    else
        # If a manual region was provided via --region, use it; otherwise run slurp as before.
        if [[ -n "$MANUAL_REGION" ]]; then
            region="$MANUAL_REGION"
        else
            if ! region="$(slurp 2>&1)"; then
                notify-send "Recording cancelled" "Selection was cancelled" -a 'Recorder' & disown
                exit 1
            fi
        fi
        TARGET=(--geometry "$region")
    fi

    resolve_audio
    file='./recording_'"$(getdate)"'.mp4'
    notify-send "Starting recording" "${file#./}" -a 'Recorder' & disown
    wf-recorder "${TARGET[@]}" --pixel-format yuv420p -f "$file" "${WF_AUDIO[@]}"
fi
