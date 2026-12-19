pragma Singleton
import QtQuick
import Quickshell
import qs.common

// Clima actual y pronóstico (24 h, 7 días) desde Open-Meteo (sin API key): primero la ciudad → coordenadas, luego el pronóstico.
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
    property int rainChance: 0           // % máximo de hoy
    property var hourly: []              // próximas 24 h: { time, temp, icon, rain }
    property var daily: []               // 7 días: { date, icon, description, max, min, rain }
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
            // timezone=auto: horas locales sin zona → new Date() las toma como locales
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

    // Códigos WMO → ícono de Material Symbols
    function iconFor(code, day) {
        if (code === 0) return [day ? "clear_day" : "clear_night", "Clear"];
        if (code <= 2) return [day ? "partly_cloudy_day" : "partly_cloudy_night", "Partly cloudy"];
        if (code === 3) return ["cloud", "Cloudy"];
        if (code <= 48) return ["foggy", "Fog"];
        if (code <= 57) return ["rainy_light", "Drizzle"];
        if (code <= 67) return ["rainy", "Rain"];
        if (code <= 77) return ["weather_snowy", "Snow"];
        if (code <= 82) return ["rainy_heavy", "Showers"];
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
