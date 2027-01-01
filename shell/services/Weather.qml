pragma Singleton
import QtQuick
import Quickshell
import qs.common

// Current weather and forecast (24 h, 7 days) from Open-Meteo (no API key): first city → coordinates, then the forecast.
Singleton {
    id: root
    property bool ready: false
    property int temperature: 0
    property string icon: "cloud"
    property string description: ""
    property bool isDay: true
    property int feelsLike: 0
    property int humidity: 0
    property int wind: 0                 // km/h
    property string sunrise: ""          // HH:mm
    property string sunset: ""
    property real uvIndex: 0
    property int rainChance: 0           // today's max %
    property var hourly: []              // next 24 h: { time, temp, icon, rain }
    property var daily: []               // 7 days: { date, icon, description, max, min, rain }
    property date updated
    property string place: ""

    property real lat: NaN
    property real lon: NaN
    readonly property string city: Config.options.weather.city

    onCityChanged: { lat = NaN; refresh(); }

    function get(url, done) {
        const req = new XMLHttpRequest();
        req.onreadystatechange = () => {
            if (req.readyState !== XMLHttpRequest.DONE) return;
            if (req.status === 200) done(JSON.parse(req.responseText));
            else console.warn(`[Weather] HTTP ${req.status} ${url}`);
        };
        req.open("GET", url);
        req.send();
    }

    function refresh() {
        if (!city) return;
        if (isNaN(lat)) {
            get(`https://geocoding-api.open-meteo.com/v1/search?count=1&name=${encodeURIComponent(city)}`, r => {
                if (!r.results || !r.results.length) { console.warn(`[Weather] City not found: ${city}`); return; }
                const res = r.results[0];
                place = [res.name, res.admin1, res.country].filter(Boolean).join(", ");
                lat = res.latitude; lon = res.longitude; refresh();
            });
            return;
        }
        const query = "current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code,is_day"
            + "&hourly=temperature_2m,weather_code,precipitation_probability,is_day&forecast_hours=24"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,precipitation_probability_max,uv_index_max&forecast_days=7";
        get(`https://api.open-meteo.com/v1/forecast?latitude=${lat}&longitude=${lon}&${query}&timezone=auto`, r => {
            const c = r.current, h = r.hourly, d = r.daily;
            temperature = Math.round(c.temperature_2m);
            feelsLike = Math.round(c.apparent_temperature);
            humidity = c.relative_humidity_2m;
            wind = Math.round(c.wind_speed_10m);
            isDay = c.is_day === 1;
            const m = iconFor(c.weather_code, isDay);
            icon = m[0]; description = m[1];
            // timezone=auto: local times without a zone → new Date() takes them as local
            hourly = h.time.map((t, i) => ({ time: new Date(t), temp: Math.round(h.temperature_2m[i]),
                icon: iconFor(h.weather_code[i], h.is_day[i] === 1)[0], rain: h.precipitation_probability[i] ?? 0 }));
            daily = d.time.map((t, i) => {
                const w = iconFor(d.weather_code[i], true);
                return { date: new Date(t + "T00:00"), icon: w[0], description: w[1], max: Math.round(d.temperature_2m_max[i]),
                    min: Math.round(d.temperature_2m_min[i]), rain: d.precipitation_probability_max[i] ?? 0 };
            });
            sunrise = d.sunrise[0].slice(11, 16); sunset = d.sunset[0].slice(11, 16);
            uvIndex = d.uv_index_max[0] ?? 0; rainChance = d.precipitation_probability_max[0] ?? 0;
            updated = new Date(); ready = true;
        });
    }

    // WMO codes → Material Symbols icon. rainy_light/rainy_heavy are just the drops, no cloud: everything is "rainy"
    // Color of a temperature on a fixed scale: the same color means the same thing any
    // week. 10° blue, 17° light blue, 24° yellow, 30° orange, 35° red
    readonly property var tempScale: [[10, [122, 162, 247]], [17, [125, 207, 255]], [24, [224, 175, 104]], [30, [255, 158, 100]], [35, [247, 118, 142]]]
    function tempColor(t) {
        const s = tempScale;
        let c = s[s.length - 1][1];
        if (t <= s[0][0]) c = s[0][1];
        else for (let i = 1; i < s.length; i++) {
            if (t > s[i][0]) continue;
            const k = (t - s[i - 1][0]) / (s[i][0] - s[i - 1][0]), a = s[i - 1][1], b = s[i][1];
            c = a.map((v, j) => v + (b[j] - v) * k);
            break;
        }
        return Qt.rgba(c[0] / 255, c[1] / 255, c[2] / 255, 1);
    }

    // Sky colors [top, bottom] for the weather panel: real ones, not the theme's. Dark enough for white text
    readonly property var sky: {
        updated;      // the time of day, as of the last refresh
        const minutes = s => { const [h, m] = (s || "0:0").split(":").map(Number); return h * 60 + m; };
        const now = new Date(), t = now.getHours() * 60 + now.getMinutes();
        const low = sunset !== "" && (Math.abs(t - minutes(sunset)) < 40 || Math.abs(t - minutes(sunrise)) < 40);
        const kind = /^clear/.test(icon) ? "clear" : /^partly/.test(icon) ? "partly" : ["rainy", "thunderstorm"].includes(icon) ? "rain" : "cloud";
        return ({
            night: { clear: ["#0b1030", "#2b3575"], partly: ["#111839", "#323c6c"], cloud: ["#1b2a4d", "#46536a"], rain: ["#131b30", "#33415a"] },
            low: { clear: ["#2b2f6b", "#b8664e"], partly: ["#33335f", "#9a6462"], cloud: ["#3a3a5c", "#7b6070"], rain: ["#2a3048", "#5a5468"] },
            day: { clear: ["#1f5cab", "#4384c6"], partly: ["#2f619c", "#5583b0"], cloud: ["#465974", "#68778d"], rain: ["#33425a", "#586880"] }
        })[low ? "low" : isDay ? "day" : "night"][kind];
    }

    function iconFor(code, day) {
        if (code === 0) return [day ? "clear_day" : "clear_night", "Clear"];
        if (code <= 2) return [day ? "partly_cloudy_day" : "partly_cloudy_night", "Partly cloudy"];
        if (code === 3) return ["cloud", "Cloudy"];
        if (code <= 48) return ["foggy", "Fog"];
        if (code <= 57) return ["rainy", "Drizzle"];
        if (code <= 67) return ["rainy", "Rain"];
        if (code <= 77) return ["weather_snowy", "Snow"];
        if (code <= 82) return ["rainy", "Showers"];
        return ["thunderstorm", "Storm"];
    }

    Timer {
        interval: Math.max(5, Config.options.weather.refreshMinutes) * 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
