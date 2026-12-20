pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Sonido: dispositivo y volumen de salida y de entrada, ecualizador, supresión de ruido del micrófono y el
// volumen de cada app. Ecualizador y supresión son filter-chains de PipeWire que manejan los scripts de
// scripts/audio (el ecualizador es el mismo del shell viejo: comparten estado y servicio).
Page {
    id: page
    title: "Sound"
    description: "Output and input devices, equalizer and per-app volume."
    readonly property var cfg: Config.options.sound

    // Sin los effect_* (ecualizador y supresión de ruido del shell): WirePlumber ya los pone delante solo
    readonly property var sinks: Pipewire.nodes.values.filter(n => n.audio && n.isSink && !n.isStream && !(n.name ?? "").startsWith("effect_"))
    readonly property var sources: Pipewire.nodes.values.filter(n => n.audio && !n.isSink && !n.isStream && !(n.name ?? "").endsWith(".monitor") && !(n.name ?? "").startsWith("effect_"))
    PwObjectTracker { objects: [...page.sinks, ...page.sources, ...Audio.streams] }

    function nameOf(n) { return n?.description || n?.nickname || n?.name || "—"; }
    function deviceIcon(n) {
        const s = ((n?.description ?? "") + " " + (n?.name ?? "")).toLowerCase();
        return s.includes("bluez") || s.includes("headphone") || s.includes("headset") ? "headphones"
            : s.includes("hdmi") || s.includes("displayport") ? "tv"
            : s.includes("usb") ? "usb" : "speaker";
    }

    Section {
        icon: "speaker"; title: "Output"
        SettingRow {
            divider: false
            label: "Device"; description: "Where system audio plays"
            Dropdown {
                minWidth: Theme.s(280)
                options: page.sinks.map(n => ({ value: n, label: page.nameOf(n), icon: page.deviceIcon(n) }))
                value: Pipewire.defaultAudioSink
                onPicked: v => Pipewire.preferredDefaultAudioSink = v
            }
        }
        SettingRow {
            label: "Volume"
            Row {
                spacing: Theme.s(6)
                BarButton { implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); anchors.verticalCenter: parent.verticalCenter
                    Icon { text: Audio.sinkMuted ? "volume_off" : "volume_up"; color: Audio.sinkMuted ? Theme.error : Theme.textDim }
                    onClicked: Audio.toggleMute() }
                ValueSlider { anchors.verticalCenter: parent.verticalCenter; value: Audio.volume; to: Audio.maxVolume; suffix: "%"; displayFactor: 100; onMoved: v => Audio.setVolume(v) }
            }
        }
        SettingRow {
            label: "Per-device volume"; description: "Each output remembers its level and gets it back when it's the default again"
            Switch { checked: page.cfg.perDeviceVolume; onToggled: page.cfg.perDeviceVolume = !page.cfg.perDeviceVolume }
        }
        // Con el volumen por dispositivo encendido: el nivel de cada salida, editable aunque no sea la activa
        Repeater {
            model: page.cfg.perDeviceVolume ? page.sinks : []
            SettingRow {
                id: devRow
                required property var modelData
                readonly property bool isDefault: modelData === Pipewire.defaultAudioSink
                readonly property real level: isDefault ? Audio.volume : (page.cfg.deviceVolumes?.[modelData.name] ?? modelData.audio?.volume ?? 0)
                icon: page.deviceIcon(modelData)
                label: page.nameOf(modelData)
                description: isDefault ? "In use now" : page.cfg.deviceVolumes?.[modelData.name] !== undefined ? "Applied when it becomes the default" : "Not saved yet"
                ValueSlider {
                    value: Math.min(devRow.level, Audio.maxVolume); to: Audio.maxVolume; suffix: "%"; displayFactor: 100
                    onMoved: v => {
                        const r = Math.round(v * 100) / 100;
                        if (devRow.isDefault) Audio.setVolume(r);
                        else if (devRow.modelData.audio) devRow.modelData.audio.volume = r;
                        page.cfg.deviceVolumes = Object.assign({}, page.cfg.deviceVolumes, { [devRow.modelData.name]: r });
                    }
                }
            }
        }
        SettingRow {
            label: "Over-amplification"; description: "Allow volume above 100%, up to 150% (may distort)"
            Switch { checked: page.cfg.overAmplify; onToggled: page.cfg.overAmplify = !page.cfg.overAmplify }
        }
    }

    // --- Ecualizador ---------------------------------------------------------------------------------------
    readonly property string eqScript: Quickshell.shellPath("scripts/audio/equalizer.py")
    property var eq: ({ enabled: false, freqs: [31, 63, 125, 250, 500, 1000, 2000, 4000, 8000, 16000], presets: {}, limit: 12 })
    property var eqGains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    property string eqPreset: "Flat"
    property bool eqToggling: false
    property string eqError: ""

    function setEqGain(index, value) {
        const gains = eqGains.slice();
        gains[index] = Math.round(value * 2) / 2;     // pasos de 0,5 dB
        eqGains = gains;
        eqPreset = presetMatching(gains);
        eqApply.restart();
    }
    function setEqPreset(name) {
        eqGains = eq.presets[name].slice();
        eqPreset = name;
        eqApply.restart();
    }
    function presetMatching(gains) {
        for (const name of Object.keys(eq.presets ?? {}))
            if (eq.presets[name].every((g, i) => g === gains[i])) return name;
        return "Custom";
    }
    function freqLabel(f) { return f >= 1000 ? `${f / 1000}k` : `${f}`; }

    Process {
        id: eqStatus
        running: true
        command: ["python3", page.eqScript, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    if (!r.ok) return;
                    page.eq = r; page.eqGains = r.gains; page.eqPreset = r.preset;
                } catch (e) {}
            }
        }
    }
    // Mientras se arrastra una banda se aplica cuando el mouse se detiene un momento
    Timer {
        id: eqApply
        interval: 120
        onTriggered: Quickshell.execDetached(["python3", page.eqScript, "set", ...page.eqGains.map(String), "--preset", page.eqPreset])
    }
    Process {
        id: eqToggle
        stdout: StdioCollector { id: eqToggleOut }
        onExited: code => {
            page.eqToggling = false;
            try { page.eqError = code === 0 ? "" : (JSON.parse(eqToggleOut.text).error ?? "Failed"); } catch (e) { page.eqError = "Failed"; }
            eqStatus.running = true;
        }
    }
    function toggleEq(on) {
        eqToggling = true;
        eqToggle.command = ["python3", eqScript, on ? "enable" : "disable"];
        eqToggle.running = true;
    }

    function gainLabel(g) { return g > 0 ? `+${g}` : g < 0 ? `−${-g}` : "0"; }
    readonly property var presetNames: Object.keys(eq.presets ?? {})

    Section {
        icon: "equalizer"; title: "Equalizer"
        subtitle: page.eqError || (page.eqToggling ? "Turning on…" : page.eq.enabled ? "" : "Off · changes are kept")
        actions: [
            Segmented {
                anchors.verticalCenter: parent.verticalCenter
                opacity: page.eq.enabled ? 1 : 0.55
                options: [...page.presetNames, ...(page.eqPreset === "Custom" ? ["Custom"] : [])]
                value: page.eqPreset
                onPicked: v => { if (v !== "Custom") page.setEqPreset(v); }
            },
            Switch { anchors.verticalCenter: parent.verticalCenter; checked: page.eq.enabled; enabled: !page.eqToggling
                onToggled: page.toggleEq(!page.eq.enabled) }
        ]

        // Bandas: valor arriba, riel fino que se llena desde 0 dB, perilla de píldora y la curva que las une.
        // Se arrastra cada una (±12 dB); doble clic la vuelve a 0.
        Item {
            id: graph
            width: parent.width
            height: valueH + plotH + freqH + Theme.s(18)
            opacity: page.eq.enabled ? 1 : 0.55
            Behavior on opacity { Anim { duration: 200 } }
            readonly property real axisW: Theme.s(30)
            readonly property real valueH: Theme.s(28)
            readonly property real plotH: Theme.s(110)
            readonly property real freqH: Theme.s(22)
            readonly property real plotTop: Theme.s(10) + valueH
            readonly property real colW: (width - axisW) / page.eq.freqs.length
            readonly property real limit: page.eq.limit ?? 12
            function xOf(i) { return axisW + colW * (i + 0.5); }
            function yOf(g) { return plotTop + plotH * (1 - (g + limit) / (2 * limit)); }

            Repeater {
                model: [graph.limit, 0, -graph.limit]
                Label {
                    required property real modelData
                    width: graph.axisW - Theme.s(8); horizontalAlignment: Text.AlignRight
                    y: graph.yOf(modelData) - height / 2
                    text: page.gainLabel(modelData)
                    font.pixelSize: Theme.s(10.5); color: Theme.outline
                }
            }
            Rectangle { x: graph.axisW; y: graph.yOf(0); width: graph.width - graph.axisW; height: 1; color: Theme.outlineDim }

            // Curva suave (bezier entre bandas) detrás de las perillas
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.4)
                    strokeWidth: Theme.s(2); fillColor: "transparent"; capStyle: ShapePath.RoundCap
                    PathSvg {
                        path: {
                            const pts = page.eq.freqs.map((f, i) => [graph.xOf(i), graph.yOf(page.eqGains[i] ?? 0)]);
                            let d = `M ${pts[0][0]} ${pts[0][1]}`;
                            for (let i = 1; i < pts.length; i++) {
                                const [x0, y0] = pts[i - 1], [x1, y1] = pts[i], cx = (x0 + x1) / 2;
                                d += ` C ${cx} ${y0} ${cx} ${y1} ${x1} ${y1}`;
                            }
                            return d;
                        }
                    }
                }
            }

            Repeater {
                model: page.eq.freqs
                Item {
                    id: band
                    required property int index
                    required property int modelData
                    readonly property real gain: page.eqGains[index] ?? 0
                    readonly property real handleY: graph.yOf(gain)
                    x: graph.xOf(index) - width / 2
                    width: graph.colW
                    height: graph.height

                    Label { anchors.horizontalCenter: parent.horizontalCenter; y: Theme.s(4)
                        text: page.gainLabel(band.gain); font.pixelSize: Theme.s(12); font.weight: Font.Medium
                        color: band.gain > 0 ? Theme.textHi : Theme.textDim }
                    Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: graph.plotTop; width: Theme.s(4); height: graph.plotH
                        radius: width / 2; color: Theme.layer4 }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter; width: Theme.s(4); radius: width / 2; color: Theme.primary
                        y: Math.min(band.handleY, graph.yOf(0)); height: Math.abs(band.handleY - graph.yOf(0))
                        Behavior on y { enabled: !bandMouse.pressed; Anim { duration: 350 } }
                        Behavior on height { enabled: !bandMouse.pressed; Anim { duration: 350 } }
                    }
                    // Perilla: píldora clara con un aro del color de la tarjeta
                    Rectangle {
                        id: handle
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: band.handleY - height / 2
                        width: (bandMouse.containsMouse || bandMouse.pressed ? Theme.s(22) : Theme.s(18)) + Theme.s(6)
                        height: Theme.s(6) + Theme.s(6); radius: height / 2
                        color: Theme.layer1
                        Behavior on y { enabled: !bandMouse.pressed; Anim { duration: 350 } }
                        Behavior on width { Anim { duration: 150 } }
                        Rectangle { anchors.centerIn: parent; width: parent.width - Theme.s(6); height: Theme.s(6); radius: height / 2; color: Theme.textHi }
                    }
                    Label { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: Theme.s(4) }
                        text: page.freqLabel(band.modelData); font.pixelSize: Theme.s(11); color: Theme.textDim }
                    MouseArea {
                        id: bandMouse
                        preventStealing: true   // el arrastre sigue aunque el mouse se salga en vertical
                        x: (parent.width - Theme.s(34)) / 2; width: Theme.s(34)
                        y: graph.plotTop - Theme.s(8); height: graph.plotH + Theme.s(16)
                        hoverEnabled: true
                        cursorShape: Qt.SizeVerCursor
                        function update(my) {
                            const ratio = 1 - (my + y - graph.plotTop) / graph.plotH;
                            page.setEqGain(band.index, Math.max(-graph.limit, Math.min(graph.limit, ratio * 2 * graph.limit - graph.limit)));
                        }
                        onPressed: m => update(m.y)
                        onPositionChanged: m => { if (pressed) update(m.y); }
                        onDoubleClicked: page.setEqGain(band.index, 0)
                    }
                }
            }
        }
    }

    // --- Supresión de ruido -----------------------------------------------------------------------------
    readonly property string nsScript: Quickshell.shellPath("scripts/audio/noise_suppression.py")
    property var ns: ({ available: true, enabled: false, package: "noise-suppression-for-voice" })
    property bool nsToggling: false
    property string nsError: ""
    Process {
        id: nsStatus
        running: true
        command: ["python3", page.nsScript, "status"]
        stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text); if (r.ok) page.ns = r; } catch (e) {} } }
    }
    Process {
        id: nsToggle
        stdout: StdioCollector { id: nsToggleOut }
        onExited: code => {
            page.nsToggling = false;
            try { page.nsError = code === 0 ? "" : (JSON.parse(nsToggleOut.text).error ?? "Failed"); } catch (e) { page.nsError = "Failed"; }
            nsStatus.running = true;
        }
    }
    function toggleNs(on) {
        nsToggling = true;
        nsToggle.command = ["python3", nsScript, on ? "enable" : "disable"];
        nsToggle.running = true;
    }

    // Mezclador e Input lado a lado (1.2 : 1)
    Row {
        width: parent.width
        spacing: Theme.s(16)

        Section {
            width: (parent.width - parent.spacing) * 0.545
            icon: "tune"; title: "Volume mixer"
            // Sonidos del shell: fila fija (sus streams duran un instante y no se listan); mueve su volumen propio
            Item {
                id: sysRow
                readonly property var cfg: Config.options.sound.system
                visible: cfg.enabled
                width: parent.width; height: visible ? Theme.s(46) : 0
                Rectangle {
                    id: sysIcon
                    width: Theme.s(28); height: width; radius: Theme.s(7)
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.layer3
                    Icon { anchors.centerIn: parent; text: "notifications_active"; size: Theme.s(17); color: Theme.text }
                }
                Label { id: sysName; anchors { left: sysIcon.right; leftMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                    width: Theme.s(84); text: "System sounds"; color: Theme.text; elide: Text.ElideRight }
                Slider { anchors { left: sysName.right; leftMargin: Theme.s(8); right: sysPct.left; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                    value: sysRow.cfg.volume; onMoved: v => { sysRow.cfg.volume = Math.max(0.05, Math.round(v * 20) / 20); sysSample.restart(); } }
                Timer { id: sysSample; interval: 350; onTriggered: SystemSounds.preview("notification", false, true) }
                Label { id: sysPct; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: Theme.s(38); horizontalAlignment: Text.AlignRight
                    text: Math.round(sysRow.cfg.volume * 100) + "%"; font.pixelSize: Theme.s(11.5); color: Theme.textDim }
            }
            Label {
                visible: Audio.streams.length === 0 && !sysRow.visible
                width: parent.width; topPadding: Theme.s(16); bottomPadding: Theme.s(16)
                text: "No app is playing sound"; color: Theme.textDim; font.pixelSize: Theme.s(12.5)
            }
            Repeater {
                model: Audio.streams
                delegate: Item {
                    id: stream
                    required property var modelData
                    required property int index
                    width: parent.width; height: Theme.s(46)
                    Rectangle { visible: stream.index > 0 || sysRow.visible; width: parent.width; height: 1; color: Theme.line }
                    // Ícono en un recuadro; clic silencia
                    Rectangle {
                        id: sIcon
                        width: Theme.s(28); height: width; radius: Theme.s(7)
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.layer3
                        opacity: stream.modelData.audio.muted ? 0.45 : 1
                        AppIcon { anchors.centerIn: parent; size: Theme.s(18)
                            source: AppIcons.forApp(Audio.streamIcon(stream.modelData)); fallback: "music_note" }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: stream.modelData.audio.muted = !stream.modelData.audio.muted }
                    }
                    Label { id: sName; anchors { left: sIcon.right; leftMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                        width: Theme.s(84); text: Audio.streamName(stream.modelData); color: Theme.text }
                    Slider { anchors { left: sName.right; leftMargin: Theme.s(8); right: pct.left; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                        value: stream.modelData.audio.volume; onMoved: v => stream.modelData.audio.volume = v }
                    Label { id: pct; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: Theme.s(38); horizontalAlignment: Text.AlignRight
                        text: stream.modelData.audio.muted ? "Muted" : Math.round(stream.modelData.audio.volume * 100) + "%"
                        font.pixelSize: Theme.s(11.5); color: stream.modelData.audio.muted ? Theme.error : Theme.textDim }
                }
            }
        }

        Section {
            width: (parent.width - parent.spacing) * 0.455
            icon: "mic"; title: "Input"
            Item {
                width: parent.width; height: Theme.s(52)
                Dropdown {
                    width: parent.width; anchors.verticalCenter: parent.verticalCenter
                    options: page.sources.map(n => ({ value: n, label: page.nameOf(n), icon: "mic_external_on" }))
                    value: Pipewire.defaultAudioSource
                    onPicked: v => Pipewire.preferredDefaultAudioSource = v
                }
            }
            Item {
                width: parent.width; height: Theme.s(44)
                Rectangle { width: parent.width; height: 1; color: Theme.line }
                BarButton { id: micMute; implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); anchors.verticalCenter: parent.verticalCenter
                    tooltip: Audio.sourceMuted ? "Unmute" : "Mute"
                    Icon { text: Audio.sourceMuted ? "mic_off" : "mic"; size: Theme.s(18); color: Audio.sourceMuted ? Theme.error : Theme.textDim }
                    onClicked: Audio.toggleMicMute() }
                Slider { anchors { left: micMute.right; leftMargin: Theme.s(8); right: micPct.left; rightMargin: Theme.s(10); verticalCenter: parent.verticalCenter }
                    value: Audio.micVolume; onMoved: v => Audio.setMicVolume(v) }
                Label { id: micPct; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: Theme.s(38); horizontalAlignment: Text.AlignRight
                    text: Math.round(Audio.micVolume * 100) + "%"; font.pixelSize: Theme.s(11.5); color: Theme.textDim }
            }
            // Nivel en vivo como onda: las últimas muestras corren de derecha a izquierda (la más nueva a la derecha);
            // el silencio queda como puntos apagados. A la derecha, el pico actual en dB
            PwNodePeakMonitor { id: micPeak; node: Audio.source; enabled: page.visible && !!Audio.source }
            Item {
                id: meter
                width: parent.width; height: Theme.s(56)
                readonly property int bars: 44
                readonly property real peak: {
                    let max = 0;
                    for (const p of micPeak.peaks) max = Math.max(max, p);
                    return Audio.sourceMuted ? 0 : Math.min(1, max);
                }
                property var history: Array(bars).fill(0)
                Timer { interval: 60; repeat: true; running: micPeak.enabled
                    onTriggered: meter.history = meter.history.slice(1).concat([Math.sqrt(meter.peak)]) }
                Rectangle { width: parent.width; height: 1; color: Theme.line }
                Rectangle {
                    id: meterIcon
                    width: Theme.s(36); height: width; radius: width / 2
                    color: Theme.layer2
                    anchors.verticalCenter: parent.verticalCenter
                    Icon { anchors.centerIn: parent; text: "graphic_eq"; size: Theme.s(18); color: Audio.sourceMuted ? Theme.error : Theme.textDim }
                }
                Rectangle {
                    id: track
                    anchors { left: meterIcon.right; leftMargin: Theme.s(12); right: dbLabel.left; rightMargin: Theme.s(12); verticalCenter: parent.verticalCenter }
                    height: Theme.s(36); radius: height / 2
                    color: Theme.layer2
                    Row {
                        id: waveRow
                        anchors { fill: parent; leftMargin: Theme.s(14); rightMargin: Theme.s(14) }
                        spacing: Theme.s(3)
                        Repeater {
                            model: meter.bars
                            Rectangle {
                                required property int index
                                readonly property real v: meter.history[index] ?? 0
                                readonly property bool lit: v > 0.06
                                anchors.verticalCenter: parent.verticalCenter
                                width: (waveRow.width - waveRow.spacing * (meter.bars - 1)) / meter.bars
                                height: lit ? Math.max(width, v * track.height * 0.78) : width
                                radius: width / 2
                                color: lit ? Theme.primary : Theme.layer4
                            }
                        }
                    }
                }
                Label {
                    id: dbLabel
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: Theme.s(52); horizontalAlignment: Text.AlignRight
                    text: Audio.sourceMuted ? "Muted" : meter.peak > 0.001 ? `${Math.round(20 * Math.log10(meter.peak))} dB` : "−∞ dB"
                    font.family: Theme.fontMono; font.pixelSize: Theme.s(12); color: Theme.textDim
                }
            }
            SettingRow {
                label: "Noise suppression"
                description: page.nsError || (!page.ns.available ? `Needs the ${page.ns.package} package`
                    : page.nsToggling ? "Turning on…" : "RNNoise filter")
                Switch { checked: page.ns.enabled; enabled: page.ns.available && !page.nsToggling; onToggled: page.toggleNs(!page.ns.enabled) }
            }
        }
    }

    // Sonidos del shell: sub-página (mockup 22·C)
    Section {
        LinkRow {
            divider: false
            icon: "notifications_active"
            label: "System sounds"
            description: {
                const c = Config.options.sound.system;
                if (!c.enabled) return "Off";
                return `${SystemSounds.onCount} of ${SystemSounds.events.length} on · ${SystemSounds.themeName(c.theme)} · ${Math.round(c.volume * 100)}%`;
            }
            onClicked: GlobalState.settingsNavigate("sound/sounds")
        }
    }
}
