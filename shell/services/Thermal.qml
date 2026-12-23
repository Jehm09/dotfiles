pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Alertas de temperatura (Settings → Lighting, mockup 27 B). Cada 2 s compara CPU, GPU y líquido con los niveles:
// uno empieza cuando un sensor pasa su número durante `hold` segundos y termina cuando todos bajan `hysteresis` °C.
// CPU y GPU salen de Resources (sin procesos nuevos) y el líquido de la API de OpenLinkHub (Lighting.liquid).
Singleton {
    id: root
    readonly property var cfg: Config.options.lighting.alerts
    readonly property var levels: Array.from(cfg.levels ?? [])
    readonly property bool enabled: cfg.enabled

    readonly property real cpu: Resources.cpuTemp
    readonly property real gpu: Resources.gpuTemp
    readonly property real liquid: Lighting.liquid
    readonly property var sensors: [["cpu", "CPU", cpu], ["gpu", "GPU", gpu], ["liquid", "Liquid", liquid]]

    // Nivel activo (-1 = normal) y desde cuándo cada nivel tiene un sensor por encima
    property int level: -1
    property var since: ({})
    property var pausedUntil: ({})          // Cancel en la cuenta regresiva: ese nivel en pausa 5 min
    property real startedAt: 0
    // Try a level…: simula un nivel 10 s (Emergency solo muestra el aviso, no apaga)
    property int simLevel: -1
    readonly property bool simulating: simLevel >= 0

    Component.onCompleted: { if (enabled) Resources.tempWatchers++; trimHistory(); }
    onEnabledChanged: { Resources.tempWatchers += enabled ? 1 : -1; if (!enabled) setLevel(-1); }

    Timer { interval: 2000; repeat: true; running: root.enabled; onTriggered: root.evaluate() }

    function over(lv, sensor, value, margin) { return lv[sensor] > 0 && !isNaN(value) && value >= lv[sensor] - margin; }
    function evaluate() {
        const now = Date.now(), s = Object.assign({}, since);
        let next = -1;
        levels.forEach((lv, i) => {
            const hot = sensors.some(x => over(lv, x[0], x[2], 0));
            if (hot) s[i] = s[i] ?? now; else delete s[i];
            const reached = hot && now - s[i] >= (lv.hold ?? 0) * 1000;
            // Ya activo: sigue hasta que todo baje `hysteresis` grados
            const holding = i <= level && sensors.some(x => over(lv, x[0], x[2], cfg.hysteresis ?? 5));
            if ((reached || holding) && !((pausedUntil[i] ?? 0) > now)) next = i;
        });
        since = s;
        if (!simulating) setLevel(next);
        sample();
    }

    // ---------- historial (Settings → Temperature alerts, mockup 31) ----------
    // El máximo de cada minuto de las mismas lecturas, una línea por minuto: "minuto,cpu,gpu,líquido,nivel".
    // Se guardan 7 días (~250 KB); al iniciar se recorta.
    readonly property string historyPath: Paths.shellState + "/thermal-history.csv"
    property var minuteMax: [NaN, NaN, NaN]
    property int minuteLevel: -1
    signal historyWritten()
    function sample() {
        minuteMax = sensors.map((x, i) => isNaN(x[2]) ? minuteMax[i] : isNaN(minuteMax[i]) ? x[2] : Math.max(minuteMax[i], x[2]));
        if (!simulating) minuteLevel = Math.max(minuteLevel, level);
    }
    function flushMinute() {
        if (minuteMax.every(v => isNaN(v))) return;
        const line = [Math.floor(Date.now() / 60000) - 1, ...minuteMax.map(v => isNaN(v) ? "" : v.toFixed(1)), minuteLevel].join(",");
        minuteMax = [NaN, NaN, NaN];
        minuteLevel = -1;
        historyProc.command = ["sh", "-c", 'mkdir -p "$(dirname "$2")" && printf "%s\\n" "$1" >> "$2"', "sh", line, historyPath];
        historyProc.running = true;
    }
    Process { id: historyProc; onExited: root.historyWritten() }
    Timer { interval: 60000; repeat: true; running: root.enabled; onTriggered: root.flushMinute() }
    function trimHistory() {
        Quickshell.execDetached(["sh", "-c", 'f="$1"; [ -f "$f" ] && [ "$(wc -l < "$f")" -gt 10080 ] && tail -n 10080 "$f" > "$f.tmp" && mv "$f.tmp" "$f"',
            "sh", historyPath]);
    }

    // Lo que está haciendo ahora, para deshacerlo al bajar
    property var applied: ({})
    function actionsFor(i) {
        if (i < 0) return [];
        const from = cfg.cumulative ? 0 : i, out = [];
        for (let k = from; k <= i; k++) for (const a of levels[k]?.actions ?? []) if (!out.includes(a)) out.push(a);
        return out;
    }
    function setLevel(i) {
        if (i === level) return;
        const prev = level, rising = i > prev;
        level = i;
        const want = actionsFor(i), had = applied;
        // Ventiladores y luces: se mantienen mientras el nivel (o uno más alto) los pida
        const fans = want.includes("fans"), lights = want.includes("lights");
        if (fans !== !!had.fans) Lighting.alertFans(fans);
        if (lights !== !!had.lights) Lighting.alertLook = lights ? { fx: "breathing", color: "#ff1a1a", color2: "#2a0000", stops: [] } : null;
        applied = { fans, lights };
        const hottest = worst(i >= 0 ? levels[i] : levels[Math.max(0, prev)]);
        if (i >= 0 && prev < 0) startedAt = Date.now();
        if (rising) {
            // Avisos, log y apagado: una vez al llegar; si subió varios niveles de golpe, los de todos los del camino
            const own = [];
            for (let k = prev + 1; k <= i; k++) for (const a of levels[k]?.actions ?? []) if (!own.includes(a)) own.push(a);
            const tag = (simulating ? "TEST " : "") + levels[i].name.toUpperCase();
            if (own.includes("log") || want.includes("log")) log(`${tag} ${readings()} → ${want.join(", ")}`);
            if (own.includes("notify") || own.includes("notifySound")) notify(i, hottest, own.includes("notifySound"));
            if (own.includes("shutdown")) startCountdown(i, hottest);
        } else {
            // Se enfrió durante la cuenta regresiva: no se apaga
            if (countdownInfo && !countdownInfo.test && i < countdownInfo.level) { log(`COOLED ${readings()}, shutdown stopped`); stopCountdown(); }
            if (i < 0 && prev >= 0 && actionsFor(prev).includes("log")) log(`NORMAL ${readings()} (${duration(Date.now() - startedAt)})`);
        }
    }

    // El sensor que más se pasó de su número en ese nivel: [nombre, valor]
    function worst(lv) {
        let best = null, gap = -Infinity;
        for (const [key, name, value] of sensors)
            if (lv && lv[key] > 0 && !isNaN(value) && value - lv[key] > gap) { gap = value - lv[key]; best = [name, value, lv[key]]; }
        return best ?? ["CPU", cpu, 0];
    }
    function readings() { return sensors.map(x => `${x[0]}=${isNaN(x[2]) ? "—" : x[2].toFixed(1)}`).join(" "); }
    function duration(ms) { const m = Math.floor(ms / 60000), s = Math.round(ms / 1000) % 60; return m ? `${m} min ${s} s` : `${s} s`; }

    // ---------- avisos ----------
    readonly property var actionText: ({ fans: "fans are at max", lights: "lights went red" })
    function notify(i, hot, loud) {
        const lv = levels[i], what = actionsFor(i).filter(a => actionText[a]).map(a => actionText[a]);
        const body = (what.length ? what.join(" and ").replace(/^./, c => c.toUpperCase()) + ". " : "")
            + `They go back when it cools below ${Math.round(hot[2] - (cfg.hysteresis ?? 5))} °C.`;
        Quickshell.execDetached(["notify-send", "-a", "Temperature alerts", "-i", "dialog-warning", "-u", loud ? "critical" : "normal",
            `${simulating ? "Test · " : ""}${lv.name} · ${hot[0]} at ${Math.round(hot[1])} °C`, body]);
    }

    // ---------- log ----------
    readonly property string logPath: Paths.shellState + "/thermal.log"
    function log(line) {
        const stamp = Qt.formatDateTime(new Date(), "yyyy-MM-dd HH:mm:ss");
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$2")" && printf "%s\\n" "$1" >> "$2"', "sh", `${stamp} ${line}`, logPath]);
    }
    function openLog() { Quickshell.execDetached(["sh", "-c", 'touch "$1" && xdg-open "$1"', "sh", logPath]); }

    // ---------- apagado con cuenta regresiva ----------
    property int countdown: 0               // segundos que faltan (0 = no hay)
    property var countdownInfo: null        // { level, sensor, value, test }
    function startCountdown(i, hot) {
        countdownInfo = { level: i, sensor: hot[0], value: Math.round(hot[1]), test: simulating };
        countdown = 5;
        tick.restart();
    }
    function stopCountdown() { countdown = 0; countdownInfo = null; tick.stop(); }
    Timer {
        id: tick
        interval: 1000; repeat: true
        onTriggered: {
            root.countdown--;
            if (root.countdown > 0) return;
            stop();
            if (root.countdownInfo?.test) { root.countdownInfo = null; return; }
            // Última mirada antes de apagar: si ya se enfrió, evaluate() detiene la cuenta
            root.evaluate();
            if (root.countdownInfo) root.shutdownNow();
        }
    }
    function shutdownNow() {
        log(`SHUTDOWN ${readings()}`);
        countdown = 0; countdownInfo = null; tick.stop();
        Session.poweroff();
    }
    function cancelCountdown() {
        if (!countdownInfo) return;
        const i = countdownInfo.level;
        if (i >= 0 && !countdownInfo.test) pausedUntil = Object.assign({}, pausedUntil, { [i]: Date.now() + 5 * 60000 });
        log(`CANCELLED shutdown ${readings()}`);
        stopCountdown();
    }

    // ---------- Try a level… ----------
    function tryLevel(i) {
        if (simulating) endTry();
        simLevel = i;
        setLevel(i);
        simTimer.restart();
    }
    function endTry() { simTimer.stop(); simLevel = -1; setLevel(-1); stopCountdown(); evaluate(); }
    Timer { id: simTimer; interval: 10000; onTriggered: root.endTry() }
}
