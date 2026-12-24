pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.common

// Holidays from festivos.com.co, cached per year in holidays.json (shared with ii). Each year is fetched
// again only when its cache is older than `calendar.holidaysRefreshDays` (the API is free, with a quota).
// The API key lives in the keyring, not in config.json, because config.json is committed.
Singleton {
    id: root

    readonly property bool owner: Quickshell.env("SHELL_DEV_ALONGSIDE") !== "1"
    readonly property string apiUrl: Config.options.calendar.holidaysApiUrl.trim() || "https://www.festivos.com.co/api/v1/festivos"
    readonly property bool enabled: Config.options.calendar.holidays
    readonly property real maxAgeMs: Math.max(1, Config.options.calendar.holidaysRefreshDays) * 86400000

    // { "2026": { fetchedAt, holidays: [ {date, name_es, name_en} ] } }
    property var cache: ({})
    property bool cacheLoaded: false
    // "YYYY-MM-DD" → names (some days have more than one)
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
    // Years that failed this session: not retried until the next cycle
    property var failedYears: ({})

    function isStale(year) { const e = cache[year]; return !e || Date.now() - e.fetchedAt >= maxAgeMs; }
    // Queues the year if it's missing or stale (the calendar calls it while navigating)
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
    // The key is re-read from the keyring before each batch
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
    // Every hour check whether the cache expired (long sessions, suspends)
    Timer {
        running: root.owner && root.enabled && root.cacheLoaded
        repeat: true
        interval: 3600000
        onTriggered: root.refreshCurrentYears()
    }
}
