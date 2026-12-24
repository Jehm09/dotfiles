pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Widgets
import qs.common
import qs.common.widgets
import qs.services
import qs.modules.settings.widgets

// Monitores. El principal (primero de display.order) decide dónde van el reloj del escritorio, el
// monitor primario de XWayland y el orden de los workspaces. El editor (posición, resolución, escala,
// HDR, encendido) cambia display.monitors del config.json compartido, con el mismo formato que el
// editor del shell viejo; el vigilante de pantallas lo pasa a monitors.lua y lo aplica.
Page {
    id: page
    title: "Display"
    description: "Your monitors as Hyprland sees them. The main one gets the desktop clock, the first workspaces and is primary for X11 games."
    readonly property var mons: Hyprland.monitors.values.map(m => m.lastIpcObject).filter(m => m && m.name)
    Component.onCompleted: Hyprland.refreshMonitors()

    function setMain(desc) {
        // display.order en el config.json compartido; watch.sh lo aplica solo
        Quickshell.execDetached(["bash", "-c",
            "f=\"$1\"; jq --arg d \"$2\" '.display.order = ([$d] + ((.display.order // []) - [$d]))' \"$f\" > \"$f.tmp\" && mv \"$f.tmp\" \"$f\"",
            "_", Paths.iiConfigJson, desc]);
    }

    // ---------- editor de monitores ----------
    // hyprctl monitors all: incluye los apagados (Hyprland.monitors solo trae los encendidos)
    property var allMons: []
    Process {
        id: monsProc
        running: true
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { page.allMons = JSON.parse(text); } catch (e) {} } }
    }
    Timer { id: monsRefresh; interval: 500; onTriggered: monsProc.running = true }
    Connections {
        target: Hyprland
        function onRawEvent(e) { if (/^(monitoradded|monitorremoved|configreloaded)/.test(e.name)) monsRefresh.restart(); }
    }

    readonly property var entries: IiConfig.data?.display?.monitors ?? []
    // Se identifican por la descripción del EDID (no cambia con el driver ni el puerto); el conector, de respaldo
    function entryOf(m) { if (!m) return null; return entries.find(e => m.description && e.desc === m.description) ?? entries.find(e => e.name === m.name) ?? null; }
    // Varios cambios en una sola escritura: [{ m, patch }]
    function upsert(changes) {
        const list = entries.slice();
        for (const { m, patch } of changes) {
            let i = list.findIndex(e => m.description && e.desc === m.description);
            if (i < 0) i = list.findIndex(e => e.name === m.name);
            const identity = m.description ? { name: m.name, desc: m.description } : { name: m.name };
            if (i >= 0) list[i] = Object.assign({}, list[i], patch, identity);
            else list.push(Object.assign({}, identity, patch));
        }
        IiConfig.write(".display.monitors", list);
    }
    // En el orden de Settings (display.order), y después los nuevos
    readonly property var ordered: {
        const order = IiConfig.displayOrder;
        const rank = m => { const i = order.findIndex(k => k === m.description || k === m.name); return i < 0 ? 999 : i; };
        // Las apagadas desde el arranque no las ve Hyprland: van igual, como apagadas, para prenderlas con su On
        const ghosts = bootOff.filter(n => !allMons.some(m => m.name === n))
            .map(n => ({ name: n, description: entries.find(e => e.name === n)?.desc ?? "", disabled: true, availableModes: [], offSinceBoot: true }));
        return allMons.concat(ghosts).sort((a, b) => rank(a) - rank(b));
    }
    // La apagada desde el arranque y todavía sin conectar cuenta como apagada aunque se haya guardado prendida
    function enabledOf(m) { if (!m || m.offSinceBoot) return false; const e = entryOf(m); return e?.enabled ?? !m.disabled; }
    readonly property var active: ordered.filter(m => enabledOf(m))
    // Solo uno encendido: se aplica en (0, 0) y no se puede apagar
    readonly property bool single: active.length === 1

    function parseMode(str) { const r = /^(\d+)x(\d+)@([\d.]+)Hz$/.exec(str); return r ? { w: +r[1], h: +r[2], hz: +r[3] } : null; }
    function hz(rate) { return parseFloat(Number(rate).toFixed(3)).toString(); }
    function modeKey(w, h, r) { return `${w}x${h}@${Number(r).toFixed(3)}`; }
    // Resolución elegida; un monitor apagado informa 0×0: la guardada o su primer modo
    function modeOf(m) {
        const e = entryOf(m), first = parseMode((m.availableModes ?? [])[0] ?? "");
        return { w: e?.width || m.width || first?.w || 1920, h: e?.height || m.height || first?.h || 1080, hz: e?.refreshRate || m.refreshRate || first?.hz || 60 };
    }
    function scaleOf(m) { return entryOf(m)?.scale ?? m.scale ?? 1; }
    function sizeOf(m) { const md = modeOf(m), sc = Math.max(0.1, scaleOf(m)); return { w: md.w / sc, h: md.h / sc }; }
    function gcd(a, b) { a = Math.abs(Math.round(a)); b = Math.abs(Math.round(b)); while (b) [a, b] = [b, a % b]; return a; }
    // Hyprland solo acepta escalas que dejan ancho y alto enteros: gcd(W,H)/k, en la grilla de 1/120, 1×–3×
    function validScales(m) {
        const md = modeOf(m), g = gcd(md.w, md.h), out = [1];
        for (let k = Math.max(1, Math.ceil(g / 3)); k <= Math.floor(g); k++)
            if ((g * 120) % k === 0 && !out.some(s => Math.abs(s - g / k) < 1e-6)) out.push(g / k);
        return out.sort((a, b) => a - b);
    }
    function scaleLabel(s) { const pct = s * 100; return `${Math.abs(pct - Math.round(pct)) < 0.05 ? Math.round(pct) : pct.toFixed(1)}%`; }

    // Posiciones del lienzo sin aplicar todavía: { nombre: { x, y } }
    property var pending: ({})
    readonly property bool hasPending: Object.keys(pending).length > 0
    property string arrange: "attached"
    property string selected: ""
    readonly property var sel: ordered.find(m => m.name === selected) ?? active[0] ?? ordered[0] ?? null
    function savedPosOf(m) { const e = entryOf(m); return { x: Math.max(0, e?.x ?? m.x), y: Math.max(0, e?.y ?? m.y) }; }
    function posOf(m) {
        if (single) return { x: 0, y: 0 };
        return pending[m.name] ?? savedPosOf(m);
    }
    // Lleva el de más arriba a la izquierda a (0, 0), para comparar disposiciones sin importar el corrimiento
    function normalized(all) {
        const vals = Object.values(all), minX = Math.min(...vals.map(v => v.x)), minY = Math.min(...vals.map(v => v.y));
        const out = {};
        for (const n in all) out[n] = { x: Math.round(all[n].x - minX), y: Math.round(all[n].y - minY) };
        return out;
    }
    // "Pegado": al soltar queda tocando al vecino más cercano (sin huecos ni encimarse), conservando la
    // altura (o el lado) donde se soltó; los bordes se alinean solo si quedan muy cerca
    function snap(m, x, y, k) {
        if (arrange === "free") return { x, y };
        const ss = sizeOf(m), align = Math.min(10 / Math.max(k, 1e-4), 48);
        const near = (v, ts) => ts.find(t => Math.abs(v - t) <= align) ?? v;
        const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
        let best = null;
        for (const o of active) {
            if (o.name === m.name) continue;
            const op = posOf(o), os = sizeOf(o);
            const L = op.x, R = op.x + os.w, T = op.y, B = op.y + os.h;
            const ys = [T, B - ss.h, T + (os.h - ss.h) / 2], xs = [L, R - ss.w, L + (os.w - ss.w) / 2];
            for (const c of [{ x: R, y: near(clamp(y, T - ss.h + 1, B - 1), ys) }, { x: L - ss.w, y: near(clamp(y, T - ss.h + 1, B - 1), ys) },
                             { x: near(clamp(x, L - ss.w + 1, R - 1), xs), y: B }, { x: near(clamp(x, L - ss.w + 1, R - 1), xs), y: T - ss.h }]) {
                const d = Math.hypot(c.x - x, c.y - y);
                if (!best || d < best.d) best = { x: c.x, y: c.y, d };
            }
        }
        return best ? { x: best.x, y: best.y } : { x: near(x, [0]), y: near(y, [0]) };
    }
    // Suelto un monitor: todos se corren para que el de más arriba a la izquierda quede en (0, 0) (si no, al pasar el
    // de la izquierda a la derecha quedaba un hueco en 0 y el dibujo se descentraba)
    // Si queda igual a lo guardado (lo soltó donde estaba) no hay nada pendiente: sin Reset/Apply
    function drop(m, x, y) {
        const all = {}, saved = {};
        for (const o of active) { all[o.name] = o.name === m.name ? { x, y } : posOf(o); saved[o.name] = savedPosOf(o); }
        const next = normalized(all), orig = normalized(saved);
        const same = Object.keys(next).every(n => Math.abs(next[n].x - orig[n].x) <= 1 && Math.abs(next[n].y - orig[n].y) <= 1);
        pending = same ? {} : next;
    }
    function applyLayout() {
        upsert(active.map(m => ({ m, patch: { x: Math.round(posOf(m).x), y: Math.round(posOf(m).y) } })));
        pending = {};
    }

    Section {
        icon: "open_with"; title: "Arrangement"
        subtitle: page.single ? "Only one monitor on: it stays at (0, 0)" : page.arrange === "attached"
            ? "Drag a monitor: it sticks to its neighbor, at the height you drop it" : "Drag a monitor: it stays exactly where you drop it"
        actions: [
            Segmented { options: [{ value: "attached", label: "Attached", icon: "join" }, { value: "free", label: "Free", icon: "open_with" }]
                value: page.arrange; onPicked: v => page.arrange = v },
            BarButton { visible: page.hasPending; implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.layer2
                onClicked: page.pending = {}; Label { text: "Reset" } },
            BarButton { visible: page.hasPending; implicitHeight: Theme.s(30); padding: Theme.s(12); baseColor: Theme.primary
                onClicked: page.applyLayout(); Label { text: "Apply"; color: Theme.textOnPrimary } }
        ]
        Rectangle {
            id: canvas
            width: parent.width
            height: Theme.s(240)
            radius: Theme.radiusControl
            color: Theme.layer2
            readonly property var bounds: {
                let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
                for (const m of page.active) {
                    const p = page.posOf(m), z = page.sizeOf(m);
                    minX = Math.min(minX, p.x); minY = Math.min(minY, p.y); maxX = Math.max(maxX, p.x + z.w); maxY = Math.max(maxY, p.y + z.h);
                }
                return isFinite(minX) ? { x: minX, y: minY, w: Math.max(1, maxX - minX), h: Math.max(1, maxY - minY) } : { x: 0, y: 0, w: 1, h: 1 };
            }
            // Escala del lienzo con aire alrededor para poder soltar a los costados; siempre centrado
            readonly property real k: Math.min(width * 0.62 / bounds.w, height * 0.7 / bounds.h)
            readonly property real ox: (width - bounds.w * k) / 2 - bounds.x * k
            readonly property real oy: (height - bounds.h * k) / 2 - bounds.y * k

            Repeater {
                model: page.active
                Rectangle {
                    id: monRect
                    required property var modelData
                    readonly property var p: page.posOf(modelData)
                    readonly property var sz: page.sizeOf(modelData)
                    readonly property bool isSel: page.sel?.name === modelData.name
                    function cx() { return canvas.ox + p.x * canvas.k; }
                    function cy() { return canvas.oy + p.y * canvas.k; }
                    x: cx(); y: cy()
                    width: sz.w * canvas.k; height: sz.h * canvas.k
                    radius: Theme.s(6)
                    color: monDrag.drag.active ? Theme.primaryContainer : isSel ? Theme.layer4 : Theme.layer3
                    border.width: isSel || monDrag.drag.active ? Theme.s(2) : 1
                    border.color: isSel || monDrag.drag.active ? Theme.primary : Theme.line
                    z: monDrag.drag.active ? 10 : isSel ? 5 : 1
                    Behavior on color { ColorAnim {} }
                    // Al soltar, todo se recentra deslizándose (mientras se arrastra sigue al mouse sin demora)
                    Behavior on x { enabled: !monDrag.drag.active; Anim { duration: 260 } }
                    Behavior on y { enabled: !monDrag.drag.active; Anim { duration: 260 } }
                    // Su fondo, apagado para que se lean los textos
                    ClippingRectangle {
                        anchors { fill: parent; margins: parent.border.width }
                        radius: Math.max(0, parent.radius - parent.border.width)
                        color: "transparent"
                        WallpaperPreview { anchors.fill: parent; output: monRect.modelData.name; sourceWidth: Theme.s(320) }
                        Rectangle { anchors.fill: parent; color: monDrag.drag.active ? Theme.primaryContainer : Theme.bg; opacity: monRect.isSel || monDrag.drag.active ? 0.45 : 0.6 }
                    }
                    // Nombre en una placa oscura: se lee igual sobre un fondo claro, oscuro o con mucho detalle
                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.min(parent.width - Theme.s(12), monLabels.implicitWidth + Theme.s(16))
                        height: monLabels.implicitHeight + Theme.s(8)
                        radius: Theme.radiusSmall
                        color: Qt.rgba(0, 0, 0, 0.62)
                        Column {
                            id: monLabels
                            anchors.centerIn: parent
                            width: parent.width - Theme.s(12)
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: Theme.s(4)
                                Icon { visible: monRect.modelData.name === Screens.mainName; text: "star"; fill: true; size: Theme.s(13); color: "#ffd479"; anchors.verticalCenter: parent.verticalCenter }
                                Label { text: monRect.modelData.model || monRect.modelData.name; color: "white"; font.weight: Font.Medium
                                    width: Math.min(implicitWidth, monLabels.width - Theme.s(17)); elide: Text.ElideRight }
                            }
                            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; font.pixelSize: Theme.s(11); color: Qt.rgba(1, 1, 1, 0.75)
                                text: `${monRect.modelData.name} · ${Math.round(monRect.p.x)}, ${Math.round(monRect.p.y)}` }
                        }
                    }
                    MouseArea {
                        id: monDrag
                        preventStealing: true   // el arrastre sigue aunque el mouse se salga en vertical
                        anchors.fill: parent
                        cursorShape: page.single ? Qt.PointingHandCursor : Qt.SizeAllCursor
                        drag.target: page.single ? null : monRect
                        drag.threshold: Theme.s(4)
                        drag.minimumX: 0; drag.minimumY: 0
                        drag.maximumX: canvas.width - monRect.width; drag.maximumY: canvas.height - monRect.height
                        onPressed: page.selected = monRect.modelData.name
                        // Un clic sin arrastrar solo lo selecciona
                        onReleased: {
                            if (!page.single && (Math.abs(monRect.x - monRect.cx()) > 0.5 || Math.abs(monRect.y - monRect.cy()) > 0.5)) {
                                const sx = (monRect.x - canvas.ox) / canvas.k, sy = (monRect.y - canvas.oy) / canvas.k;
                                const s = page.snap(monRect.modelData, sx, sy, canvas.k);
                                page.drop(monRect.modelData, s.x, s.y);
                            }
                            monRect.x = Qt.binding(monRect.cx); monRect.y = Qt.binding(monRect.cy);
                        }
                    }
                }
            }
            Label { visible: page.active.length === 0; anchors.centerIn: parent; text: "No monitors detected"; color: Theme.textDim }
        }
    }

    Section {
        id: monSection
        icon: "monitor"; title: "Monitor"
        readonly property var m: page.sel
        readonly property var e: m ? page.entryOf(m) : null
        visible: !!m
        actions: [
            Segmented {
                options: page.ordered.map(o => ({ value: o.name, label: o.name }))
                value: monSection.m?.name ?? ""; onPicked: v => page.selected = v
            }
        ]
        SettingRow {
            divider: false
            icon: "power_settings_new"
            label: "On"
            description: page.single && page.enabledOf(monSection.m) ? "It's the only one on: it can't be turned off"
                : page.bootOff.includes(monSection.m?.name) && !page.enabledOf(monSection.m)
                ? "Stays off from power on, so restarts are quick. Turn it on whenever you want to use it"
                : (monSection.m?.description ?? "")
            Switch { checked: page.enabledOf(monSection.m); enabled: !(page.single && page.enabledOf(monSection.m)) && !page.bootOffBusy
                onToggled: page.setOn(monSection.m, !page.enabledOf(monSection.m)) }
        }
        // Como en Windows: "Make this my main display" en la pantalla elegida
        SettingRow {
            id: mainRow
            readonly property bool isMain: monSection.m?.name === Screens.mainName
            icon: "star"; label: "Main monitor"
            description: isMain ? "This is the main one: desktop clock, first workspaces, primary for X11 games"
                : "Make it the main one: it gets the desktop clock, the first workspaces and is primary for X11 games"
            Switch { checked: mainRow.isMain; enabled: !mainRow.isMain && page.enabledOf(monSection.m)
                onToggled: page.setMain(monSection.m.description) }
        }
        SettingRow {
            visible: !monSection.m?.offSinceBoot
            icon: "aspect_ratio"; label: "Resolution and refresh rate"
            Dropdown {
                minWidth: Theme.s(240)
                readonly property var modes: {
                    const seen = {}, out = [];
                    for (const str of monSection.m?.availableModes ?? []) {
                        const md = page.parseMode(str);
                        if (!md) continue;
                        const key = page.modeKey(md.w, md.h, md.hz);
                        if (seen[key]) continue;
                        seen[key] = true;
                        out.push({ value: key, label: `${md.w}×${md.h} @ ${page.hz(md.hz)} Hz`, md });
                    }
                    return out;
                }
                options: modes
                value: { if (!monSection.m) return ""; const md = page.modeOf(monSection.m);
                    // la guardada puede venir redondeada (179.96): la más cercana de la lista
                    const same = modes.filter(o => o.md.w === md.w && o.md.h === md.h);
                    return same.sort((a, b) => Math.abs(a.md.hz - md.hz) - Math.abs(b.md.hz - md.hz))[0]?.value ?? ""; }
                onPicked: v => { const o = modes.find(x => x.value === v); if (o) page.upsert([{ m: monSection.m, patch: { width: o.md.w, height: o.md.h, refreshRate: o.md.hz } }]); }
            }
        }
        SettingRow {
            visible: !monSection.m?.offSinceBoot
            icon: "zoom_in"; label: "Scale"; description: "Only the sizes Hyprland accepts for this resolution"
            Dropdown {
                minWidth: Theme.s(140)
                readonly property var scales: monSection.m ? page.validScales(monSection.m) : [1]
                options: scales.map(s => ({ value: s, label: page.scaleLabel(s) }))
                value: { const cur = monSection.m ? page.scaleOf(monSection.m) : 1; return scales.reduce((a, b) => Math.abs(b - cur) < Math.abs(a - cur) ? b : a, scales[0]); }
                onPicked: v => page.upsert([{ m: monSection.m, patch: { scale: v } }])
            }
        }
        SettingRow {
            icon: "hdr_on"; label: "HDR (experimental)"
            description: "Only for HDR monitors: 10-bit color and the HDR transfer. If the picture looks wrong, turn it off."
            Switch { checked: monSection.e?.hdr ?? false; enabled: page.enabledOf(monSection.m)
                onToggled: page.upsert([{ m: monSection.m, patch: { hdr: !(monSection.e?.hdr ?? false) } }]) }
        }
        SettingRow {
            visible: monSection.e?.hdr ?? false
            icon: "brightness_6"; label: "Normal content brightness"; description: "Regular (SDR) content looks dull in HDR"
            ValueSlider {
                id: sdrSlider
                property real shown: monSection.e?.sdrBrightness ?? 1
                value: shown; from: 1; to: 2; stepSize: 0.05; suffix: "%"; displayFactor: 100
                // Cada guardado vuelve a aplicar los monitores: se guarda al dejar de mover
                onMoved: v => { shown = v; sdrSave.restart(); }
                Timer { id: sdrSave; interval: 500; onTriggered: page.upsert([{ m: monSection.m, patch: { sdrBrightness: Math.round(sdrSlider.shown * 100) / 100 } }]) }
            }
        }
    }

    // display.workspaces y display.vrr del config.json compartido: el vigilante de pantallas
    // (`shellctl display watch`, o watch.sh en la sesión de end-4) los pasa a workspaces.lua / monitors.lua
    readonly property var ws: IiConfig.data?.display?.workspaces ?? ({})
    readonly property int perMonitor: Math.max(1, ws.perMonitor ?? 5)
    // ---------- pantallas apagadas desde el arranque (video=<conector>:d, la pone `setup limine console`) ----------
    // Una TV en standby conectada colgaba el driver de NVIDIA al cerrar el login; queda fuera hasta que se conecta acá
    property var bootOff: []
    property bool bootOffConnected: false
    property bool bootOffBusy: false
    Process {
        id: bootOffProc
        running: true
        command: ["bash", "-c", 'tr " " "\\n" </proc/cmdline | sed -n "s/^video=\\(.*\\):d$/\\1/p"; echo "--"; systemctl is-active shell-outputs.service']
        stdout: StdioCollector { onStreamFinished: {
            const [names, state] = text.split("--\n");
            page.bootOff = names.split("\n").filter(n => n);
            page.bootOffConnected = (state ?? "").trim() === "active";
        } }
    }
    // On/Off de una pantalla: la apagada desde el arranque se conecta antes de prenderla, y se desconecta después de
    // apagarla (cuando Hyprland ya la soltó). Al apagar o reiniciar, Session.qml también la desconecta
    function setOn(m, on) {
        const fromBoot = bootOff.includes(m.name);
        if (on && fromBoot && !bootOffConnected) { bootOffToggle.turnOn = m; bootOffToggle.connect = true; bootOffBusy = true; bootOffToggle.running = true; return; }
        upsert([{ m, patch: { enabled: on } }]);
        if (!on && fromBoot && bootOffConnected && !bootOff.some(n => n !== m.name && enabledOf(ordered.find(o => o.name === n)))) { bootOffBusy = true; bootOffRelease.restart(); }
    }
    Timer { id: bootOffRelease; interval: 1500; onTriggered: { bootOffToggle.turnOn = null; bootOffToggle.connect = false; bootOffToggle.running = true; } }
    Process {
        id: bootOffToggle
        property bool connect: false
        property var turnOn: null
        command: ["systemctl", connect ? "start" : "stop", "shell-outputs.service"]
        onExited: (code) => {
            page.bootOffBusy = false; bootOffProc.running = true; monsRefresh.restart();
            if (connect && code === 0 && turnOn) { page.upsert([{ m: turnOn, patch: { enabled: true } }]); page.selected = turnOn.name; }
            turnOn = null;
        }
    }
    Section {
        icon: "workspaces"; title: "Workspaces"
        SettingRow {
            divider: false
            icon: "view_column"
            label: "Workspaces per monitor"
            description: `Each monitor gets its own set, in the main-monitor order: 1–${page.perMonitor} on the first, ${page.perMonitor + 1}–${page.perMonitor * 2} on the second…`
            Row {
                spacing: Theme.s(4)
                BarButton { implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); baseColor: Theme.layer2; enabled: page.perMonitor > 1
                    onClicked: IiConfig.write(".display.workspaces.perMonitor", page.perMonitor - 1)
                    Icon { text: "remove"; color: parent.enabled ? Theme.text : Theme.textDim } }
                Label { width: Theme.s(34); height: Theme.s(30); horizontalAlignment: Text.AlignHCenter; text: page.perMonitor; color: Theme.textHi; font.weight: Font.Medium }
                BarButton { implicitWidth: Theme.s(30); implicitHeight: Theme.s(30); baseColor: Theme.layer2; enabled: page.perMonitor < 30
                    onClicked: IiConfig.write(".display.workspaces.perMonitor", page.perMonitor + 1)
                    Icon { text: "add"; color: parent.enabled ? Theme.text : Theme.textDim } }
            }
        }
        SettingRow {
            icon: "loop"
            label: "Cycle workspaces"
            description: page.ws.cycle ? "Past the last workspace you're back at the first; Ctrl+Super+↑/↓ stay in the same set"
                                       : "Ctrl+Super+↑/↓ open the next set of workspaces on that monitor"
            Switch { checked: !!page.ws.cycle; onToggled: IiConfig.write(".display.workspaces.cycle", !page.ws.cycle) }
        }
    }
    Section {
        icon: "animation"; title: "FreeSync (VRR)"
        SettingRow {
            divider: false
            label: "Variable refresh rate"
            description: "The refresh rate follows the game's frame rate. Only monitors with FreeSync on in their own menu use it."
            Segmented {
                options: [{ value: 0, label: "Off" }, { value: 1, label: "Always" }, { value: 2, label: "Fullscreen" }, { value: 3, label: "Games & video" }]
                value: IiConfig.data?.display?.vrr ?? 0
                onPicked: v => IiConfig.write(".display.vrr", v)
            }
        }
    }
    Section {
        icon: "info"; title: "Details"
        Repeater {
            model: page.mons
            delegate: SettingRow {
                required property var modelData
                required property int index
                divider: index > 0
                label: modelData.description
                description: `Position ${modelData.x}, ${modelData.y} · ${modelData.vrr ? "VRR on" : "VRR off"} · ${modelData.currentFormat ?? ""}`
                Label { text: modelData.focused ? "Focused" : ""; color: Theme.primary }
            }
        }
    }
}
