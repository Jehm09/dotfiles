pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Festivos de festivos.com.co, cacheados por año en holidays.json (compartido con ii). Cada año se pide de
// nuevo solo cuando su caché supera `calendar.holidaysRefreshDays` (la API es gratuita y con cuota).
// La API key vive en el keyring, no en config.json, porque config.json se commitea.
Singleton {
    id: root

    readonly property bool owner: Quickshell.env("SHELL_DEV_ALONGSIDE") !== "1"
    readonly property string apiUrl: Config.options.calendar.holidaysApiUrl.trim() || "https://www.festivos.com.co/api/v1/festivos"
    readonly property bool enabled: Config.options.calendar.holidays
    readonly property real maxAgeMs: Math.max(1, Config.options.calendar.holidaysRefreshDays) * 86400000

    // { "2026": { fetchedAt, holidays: [ {date, name_es, name_en} ] } }
    property var cache: ({})
    property bool cacheLoaded: false
    // "YYYY-MM-DD" → nombres (hay días con más de uno)
    readonly property var byDate: {
        const result = {};
        if (!enabled) return result;
        for (const year of Object.keys(cache))
            for (const h of cache[year].holidays ?? [])
                (result[h.date] = result[h.date] ?? []).push(h.name_es || h.name_en || "");
        return result;
    }
    function on(isoDay) { return byDate[isoDay] ?? []; }

    property string apiKey: ""
    property var queue: []
    // Años que fallaron en esta sesión: no se reintentan hasta el próximo ciclo
    property var failedYears: ({})

    function isStale(year) { const e = cache[year]; return !e || Date.now() - e.fetchedAt >= maxAgeMs; }
    // Encola el año si falta o venció (el calendario lo llama al navegar)
    function ensureYear(year) {
        if (!owner || !enabled || !cacheLoaded || !isStale(year) || failedYears[year] || queue.includes(year)) return;
        queue = [...queue, year];
        if (!keyLookup.running && !fetcher.running) keyLookup.running = true;
    }
    function refreshCurrentYears() {
        failedYears = {};
        const year = new Date().getFullYear();
        ensureYear(year); ensureYear(year + 1);
    }
    function fetchNext() {
        if (queue.length === 0) return;
        if (!apiKey) { console.warn("[Holidays] No API key in the keyring, skipping."); queue = []; return; }
        const year = queue[0], sep = apiUrl.includes("?") ? "&" : "?";
        fetcher.year = year;
        fetcher.environment = { HOLIDAYS_API_KEY: apiKey };
        fetcher.command = ["bash", "-c", 'curl -sS --max-time 20 -w "\\n%{http_code}" -H "Authorization: Bearer $HOLIDAYS_API_KEY" "$1"', "_", `${apiUrl}${sep}year=${year}`];
        fetcher.running = true;
    }
    function finishYear(year, holidays) {
        queue = queue.filter(y => y !== year);
        if (holidays) {
            cache = Object.assign({}, cache, { [year]: { fetchedAt: Date.now(), holidays } });
            cacheFile.setText(JSON.stringify(cache, null, 2));
        } else failedYears = Object.assign({}, failedYears, { [year]: true });
        fetchNext();
    }

    onEnabledChanged: if (enabled) refreshCurrentYears()

    FileView {
        id: cacheFile
        path: Paths.holidaysJson
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { root.cache = JSON.parse(text()) ?? {}; } catch (e) { root.cache = {}; }
            if (!root.cacheLoaded) { root.cacheLoaded = true; root.refreshCurrentYears(); }
        }
        onLoadFailed: { root.cache = {}; root.cacheLoaded = true; root.refreshCurrentYears(); }
    }
    // La key se relee del keyring antes de cada lote
    Process {
        id: keyLookup
        command: ["bash", "-c", `${Paths.scripts}/keyring/try_lookup.sh 2>/dev/null`]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.apiKey = ((text.startsWith("{") ? JSON.parse(text) : {})?.holidays?.apiKey ?? "").trim(); }
                catch (e) { root.apiKey = ""; }
                root.fetchNext();
            }
        }
    }
    Process {
        id: fetcher
        property int year
        stdout: StdioCollector {
            onStreamFinished: {
                const cut = text.lastIndexOf("\n"), status = parseInt(text.slice(cut + 1)), body = text.slice(0, cut);
                if (status === 429) {
                    console.warn("[Holidays] Rate limited, retrying next cycle.");
                    const failed = Object.assign({}, root.failedYears);
                    root.queue.forEach(y => failed[y] = true);
                    root.failedYears = failed; root.queue = [];
                    return;
                }
                try {
                    const holidays = JSON.parse(body)?.data;
                    if (status !== 200 || !Array.isArray(holidays)) throw new Error(`HTTP ${status}`);
                    root.finishYear(fetcher.year, holidays);
                } catch (e) {
                    console.warn(`[Holidays] ${fetcher.year}: ${e.message}`);
                    root.finishYear(fetcher.year, null);
                }
            }
        }
    }
    // Cada hora revisa si la caché venció (sesiones largas, suspensiones)
    Timer {
        running: root.owner && root.enabled && root.cacheLoaded
        repeat: true
        interval: 3600000
        onTriggered: root.refreshCurrentYears()
    }
}
