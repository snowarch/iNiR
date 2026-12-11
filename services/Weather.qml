pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick

import qs.modules.common
import qs.services

Singleton {
    id: root

    readonly property bool enabled: Config.options?.weather?.enable ?? false
    readonly property int fetchInterval: (Config.options?.weather?.fetchInterval ?? 10) * 60 * 1000
    readonly property bool useUSCS: Config.options?.weather?.useUSCS ?? false
    readonly property bool hideLocation: Config.options?.weather?.hideLocation ?? false

    // Manual location config
    readonly property string configCity: Config.options?.weather?.city ?? ""
    readonly property real configLat: Config.options?.weather?.manualLat ?? 0
    readonly property real configLon: Config.options?.weather?.manualLon ?? 0
    readonly property bool enableGPS: Config.options?.weather?.enableGPS ?? false
    readonly property bool hasManualCoords: configLat !== 0 || configLon !== 0
    readonly property bool hasManualCity: configCity.length > 0

    property var location: ({ valid: false, lat: 0, lon: 0, name: "", countryCode: "" })

    // ISO 3166-1 alpha-2, lowercase, "" when the location never resolved.
    // Lets consumers make region-aware choices without geocoding again.
    readonly property string countryCode: location?.countryCode ?? ""
    // Place names in the language the shell speaks (es_AR -> "es-AR,es,en"), English last.
    readonly property string placeLanguage: {
        const code = String(Translation.languageCode || "en").replace("_", "-")
        const base = code.split("-")[0]
        return [...new Set([code, base, "en"])].join(",")
    }

    property var data: ({
        uv: "0",
        humidity: "0%",
        sunrise: "--:--",
        sunset: "--:--",
        windDir: "N",
        wCode: "113",
        description: "",
        city: "",
        wind: "0 km/h",
        precip: "0 mm",
        visib: "10 km",
        press: "1013 hPa",
        temp: "--°C",
        tempFeelsLike: "--°C",
        lastRefresh: "--:--",
        tempMax: "",
        tempMin: "",
        forecast: [], // [{ dayName, code, hi, lo, hiVal, loVal }]
        hourly: []    // [{ label, temp, code, isNight }]
    })

    // Air quality is a separate Open-Meteo endpoint, fetched after weather and
    // kept in its own property so a weather refresh never wipes it (data is
    // reassigned wholesale on each refresh). available=false → UI shows nothing.
    property var airQuality: ({
        available: false,
        aqi: "",
        scale: "",
        label: "",
        pm25: "",
        pm10: "",
        ozone: ""
    })
    // The only place a surface may take the person's city from: off under weather.hideLocation, whatever the surface.
    readonly property string visibleCity: {
        if (root.hideLocation)
            return ""
        const city = String(root.data?.city ?? "")
        if (city.length > 0 && city.toLowerCase() !== "unknown")
            return city
        return ""
    }
    readonly property bool showVisibleCity: root.visibleCity.length > 0

    // Always redact location data in logs — logs are persistent and can be
    // shared accidentally. hideLocation controls UI visibility only.
    function redactedLogCity(_city): string { return "[redacted]" }
    function redactedLogLocationName(_name): string { return "[redacted]" }
    function redactedLogCoordinates(_lat, _lon): string { return "[redacted]" }

    function isNightNow(): bool {
        const h = new Date().getHours();
        return h < 6 || h >= 18;
    }

    // ── Live sun/moon context ─────────────────────────────────────────────
    // Ticks once a minute so sun progress and moon age stay current without a
    // weather refresh. Raw ms, never gated on animationsEnabled (P0-10).
    property int _clockTick: 0
    Timer {
        id: clockTickTimer
        interval: 60000
        repeat: true
        running: true
        onTriggered: root._clockTick++
    }

    // Parse "HH:MM", "H:MM", or "hh:MM AM/PM" into minutes-of-day; -1 if unknown.
    function _timeToMinutes(s): int {
        if (!s) return -1
        const str = String(s).trim()
        const ampm = str.match(/(\d{1,2}):(\d{2})\s*([AaPp][Mm])/)
        if (ampm) {
            let h = parseInt(ampm[1]); const m = parseInt(ampm[2])
            const pm = ampm[3].toLowerCase() === "pm"
            if (h === 12) h = 0
            if (pm) h += 12
            return h * 60 + m
        }
        const hm = str.match(/(\d{1,2}):(\d{2})/)
        if (hm) return parseInt(hm[1]) * 60 + parseInt(hm[2])
        return -1
    }

    // 0..1 progress from sunrise to sunset (0 before sunrise, 1 after sunset).
    readonly property real sunProgress: {
        root._clockTick // recompute every minute
        const sr = root._timeToMinutes(root.data?.sunrise)
        const ss = root._timeToMinutes(root.data?.sunset)
        if (sr < 0 || ss < 0 || ss <= sr) return 0
        const now = new Date(); const nowMin = now.getHours() * 60 + now.getMinutes()
        if (nowMin <= sr) return 0
        if (nowMin >= ss) return 1
        return (nowMin - sr) / (ss - sr)
    }
    readonly property string sunState: {
        root._clockTick
        const sr = root._timeToMinutes(root.data?.sunrise)
        const ss = root._timeToMinutes(root.data?.sunset)
        if (sr < 0 || ss < 0) return root.isNightNow() ? "night" : "day"
        const now = new Date(); const nowMin = now.getHours() * 60 + now.getMinutes()
        return (nowMin >= sr && nowMin < ss) ? "day" : "night"
    }

    // Local lunar phase from the synodic cycle. Open-Meteo does not expose moon
    // phase, so this is computed honestly rather than faked from an API field.
    readonly property real moonAge: {
        root._clockTick
        const now = new Date()
        const ref = Date.UTC(2000, 0, 6, 18, 14, 0) // known new moon (UTC)
        const synodic = 29.530588853
        let age = ((now.getTime() - ref) / 86400000) % synodic
        if (age < 0) age += synodic
        return age
    }
    readonly property real moonIllumination: (1 - Math.cos(2 * Math.PI * (root.moonAge / 29.530588853))) / 2
    readonly property string moonPhaseName: {
        const age = root.moonAge
        if (age < 1.84566) return Translation.tr("New Moon")
        if (age < 5.53699) return Translation.tr("Waxing Crescent")
        if (age < 9.22831) return Translation.tr("First Quarter")
        if (age < 12.91963) return Translation.tr("Waxing Gibbous")
        if (age < 16.61096) return Translation.tr("Full Moon")
        if (age < 20.30228) return Translation.tr("Waning Gibbous")
        if (age < 23.99361) return Translation.tr("Last Quarter")
        if (age < 27.68493) return Translation.tr("Waning Crescent")
        return Translation.tr("New Moon")
    }

    // ── Air quality (US/EU AQI) labels ───────────────────────────────────
    function _euAqiLabel(v): string {
        if (v <= 20) return Translation.tr("Good")
        if (v <= 40) return Translation.tr("Fair")
        if (v <= 60) return Translation.tr("Moderate")
        if (v <= 80) return Translation.tr("Poor")
        if (v <= 100) return Translation.tr("Very poor")
        return Translation.tr("Extremely poor")
    }
    function _usAqiLabel(v): string {
        if (v <= 50) return Translation.tr("Good")
        if (v <= 100) return Translation.tr("Moderate")
        if (v <= 150) return Translation.tr("Unhealthy for sensitive groups")
        if (v <= 200) return Translation.tr("Unhealthy")
        if (v <= 300) return Translation.tr("Very unhealthy")
        return Translation.tr("Hazardous")
    }

    function describeWeather(code, night): string {
        const weatherCode = String(code ?? "113")
        if (weatherCode === "113" && night === true) return Translation.tr("Clear skies")
        const descriptions = {
            "113": Translation.tr("Sunny"),
            "116": Translation.tr("Partly cloudy"),
            "119": Translation.tr("Cloudy"),
            "122": Translation.tr("Overcast"),
            "143": Translation.tr("Mist"),
            "176": Translation.tr("Light rain"),
            "179": Translation.tr("Light sleet"),
            "182": Translation.tr("Light sleet"),
            "185": Translation.tr("Light sleet"),
            "200": Translation.tr("Thunderstorm"),
            "227": Translation.tr("Light snow"),
            "230": Translation.tr("Heavy snow"),
            "248": Translation.tr("Fog"),
            "260": Translation.tr("Fog"),
            "263": Translation.tr("Light drizzle"),
            "266": Translation.tr("Light drizzle"),
            "281": Translation.tr("Freezing drizzle"),
            "284": Translation.tr("Freezing drizzle"),
            "293": Translation.tr("Light rain"),
            "296": Translation.tr("Light rain"),
            "299": Translation.tr("Moderate rain"),
            "302": Translation.tr("Heavy rain"),
            "305": Translation.tr("Heavy rain"),
            "308": Translation.tr("Heavy rain"),
            "311": Translation.tr("Freezing rain"),
            "314": Translation.tr("Freezing rain"),
            "317": Translation.tr("Sleet"),
            "320": Translation.tr("Light snow"),
            "323": Translation.tr("Light snow"),
            "326": Translation.tr("Light snow"),
            "329": Translation.tr("Moderate snow"),
            "332": Translation.tr("Moderate snow"),
            "335": Translation.tr("Heavy snow"),
            "338": Translation.tr("Heavy snow"),
            "350": Translation.tr("Ice pellets"),
            "353": Translation.tr("Light showers"),
            "356": Translation.tr("Moderate showers"),
            "359": Translation.tr("Heavy showers"),
            "362": Translation.tr("Sleet showers"),
            "365": Translation.tr("Sleet showers"),
            "368": Translation.tr("Snow showers"),
            "371": Translation.tr("Snow showers"),
            "374": Translation.tr("Ice pellets"),
            "377": Translation.tr("Ice pellets"),
            "386": Translation.tr("Thunderstorm"),
            "389": Translation.tr("Thunderstorm"),
            "392": Translation.tr("Thunderstorm"),
            "395": Translation.tr("Snow storm")
        }
        return descriptions[weatherCode] ?? Translation.tr("Unknown")
    }

    function refineData(apiData) {
        if (!apiData?.current) return;
        
        const current = apiData.current;
        const astro = apiData.astronomy;
        
        let result = {};
        result.uv = current.uvIndex ?? "0";
        result.humidity = (current.humidity ?? 0) + "%";
        result.sunrise = astro?.sunrise ?? "--:--";
        result.sunset = astro?.sunset ?? "--:--";
        result.windDir = current.winddir16Point ?? "N";
        result.wCode = current.weatherCode ?? "113";
        result.description = root.describeWeather(result.wCode, root.isNightNow());
        result.city = root.location.name || "Unknown";

        if (root.useUSCS) {
            result.temp = root._degrees(current.temp_F) + "°F";
            result.tempFeelsLike = root._degrees(current.FeelsLikeF) + "°F";
            result.wind = (current.windspeedMiles ?? 0) + " mph";
            result.precip = (current.precipInches ?? 0) + " in";
            result.visib = (current.visibilityMiles ?? 0) + " mi";
            result.press = (current.pressureInches ?? 0) + " inHg";
        } else {
            result.temp = root._degrees(current.temp_C) + "°C";
            result.tempFeelsLike = root._degrees(current.FeelsLikeC) + "°C";
            result.wind = (current.windspeedKmph ?? 0) + " km/h";
            result.precip = (current.precipMM ?? 0) + " mm";
            result.visib = (current.visibility ?? 0) + " km";
            result.press = (current.pressure ?? 0) + " hPa";
        }

        // Daily + hourly forecast from wttr.in j1 `weather` array
        const days = Array.isArray(apiData.weather) ? apiData.weather : []
        const uscs = root.useUSCS
        const tUnit = uscs ? "°F" : "°C"
        let forecast = []
        for (let i = 0; i < days.length; i++) {
            const d = days[i]
            const hi = uscs ? d.maxtempF : d.maxtempC
            const lo = uscs ? d.mintempF : d.mintempC
            const code = d?.hourly?.[4]?.weatherCode ?? d?.hourly?.[0]?.weatherCode ?? "113"
            forecast.push({
                dayName: i === 0 ? Translation.tr("Today") : root._dayName(d.date),
                code: String(code),
                hi: root._degrees(hi, "--") + tUnit, lo: root._degrees(lo, "--") + tUnit,
                hiVal: parseFloat(hi), loVal: parseFloat(lo)
            })
        }
        result.forecast = forecast
        if (forecast.length > 0) { result.tempMax = forecast[0].hi; result.tempMin = forecast[0].lo }

        // Hourly: flatten today+tomorrow, keep upcoming 3-hourly slots
        let hourly = []
        const nowH = new Date().getHours()
        for (let di = 0; di < Math.min(2, days.length); di++) {
            const hrs = days[di]?.hourly ?? []
            for (let hi2 = 0; hi2 < hrs.length; hi2++) {
                const h = hrs[hi2]
                const hour = Math.floor(parseInt(h.time ?? "0") / 100)
                if (di === 0 && hour < nowH - 1) continue
                hourly.push({
                    label: (hour < 10 ? "0" + hour : "" + hour) + ":00",
                    temp: root._degrees(uscs ? h.tempF : h.tempC, "--") + "°",
                    code: String(h.weatherCode ?? "113"),
                    isNight: hour < 6 || hour >= 19
                })
            }
        }
        result.hourly = hourly.slice(0, 8)

        result.lastRefresh = Qt.formatTime(new Date(), "hh:mm");
        root.data = result;
        root._stamp()
        console.info("[Weather] Updated:", result.temp, root.redactedLogCity(result.city));
        root.fetchAirQuality();
    }

    function _degrees(value, missing = "0"): string {
        const n = Number(value)
        return value === undefined || value === null || value === "" || !Number.isFinite(n) ? missing : String(n)
    }

    function _degToCompass(deg): string {
        if (deg === undefined || deg === null || isNaN(deg)) return "N"
        const dirs = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
        const idx = Math.round(((deg % 360) / 22.5)) % 16
        return dirs[idx]
    }

    // Open-Meteo uses WMO codes; the rest of the app speaks wttr.in codes
    // (for icons + descriptions). Map so both providers render consistently.
    function _wmoToWttr(code): string {
        const c = parseInt(code)
        const m = {
            0: "113", 1: "116", 2: "116", 3: "122",
            45: "143", 48: "248",
            51: "263", 53: "266", 55: "281", 56: "281", 57: "284",
            61: "293", 63: "299", 65: "302", 66: "311", 67: "314",
            71: "323", 73: "329", 75: "335", 77: "368",
            80: "353", 81: "356", 82: "359", 85: "368", 86: "371",
            95: "200", 96: "386", 99: "392"
        }
        return m[c] ?? "113"
    }

    // Short localized weekday from an ISO-ish date string ("2026-06-07").
    function _dayName(dateStr): string {
        // A bare date is midnight UTC to JS, the evening before west of Greenwich: read it as that day, local.
        const parts = String(dateStr ?? "").slice(0, 10).split("-").map(Number)
        const d = parts.length === 3 && parts.every(Number.isFinite) ? new Date(parts[0], parts[1] - 1, parts[2]) : new Date(dateStr)
        if (isNaN(d.getTime())) return ""
        return Translation.locale.toString(d, "ddd")
    }

    function refineOpenMeteoData(apiData): void {
        const current = apiData?.current
        if (!current) return

        const units = apiData?.current_units ?? {}
        const daily = apiData?.daily ?? {}
        const sunrise = daily?.sunrise?.[0] ?? ""
        const sunset = daily?.sunset?.[0] ?? ""

        let result = {}
        result.uv = "0"
        result.humidity = (current.relative_humidity_2m ?? 0) + "%"
        result.sunrise = sunrise ? sunrise.split("T")[1] ?? sunrise : "--:--"
        result.sunset = sunset ? sunset.split("T")[1] ?? sunset : "--:--"
        result.windDir = root._degToCompass(current.wind_direction_10m)
        // Current conditions speak wttr codes too, like the daily and hourly rows.
        result.wCode = root._wmoToWttr(current.weather_code ?? 0)
        result.description = root.describeWeather(result.wCode, root.isNightNow())
        result.city = root.location.name || "Unknown"

        result.temp = (current.temperature_2m ?? 0) + (units.temperature_2m ?? (root.useUSCS ? "°F" : "°C"))
        result.tempFeelsLike = (current.apparent_temperature ?? 0) + (units.apparent_temperature ?? (root.useUSCS ? "°F" : "°C"))
        result.wind = (current.wind_speed_10m ?? 0) + " " + (units.wind_speed_10m ?? (root.useUSCS ? "mph" : "km/h"))
        result.precip = (current.precipitation ?? 0) + " " + (units.precipitation ?? (root.useUSCS ? "in" : "mm"))
        result.visib = (current.visibility ?? 0) + " " + (units.visibility ?? (root.useUSCS ? "mi" : "km"))
        result.press = (current.pressure_msl ?? 0) + " " + (units.pressure_msl ?? (root.useUSCS ? "inHg" : "hPa"))

        // Daily forecast
        const tUnit2 = units.temperature_2m ?? (root.useUSCS ? "°F" : "°C")
        const dCodes = daily?.weather_code ?? []
        const dHi = daily?.temperature_2m_max ?? []
        const dLo = daily?.temperature_2m_min ?? []
        const dTimes = daily?.time ?? []
        let forecast = []
        for (let i = 0; i < dTimes.length; i++) {
            forecast.push({
                dayName: i === 0 ? Translation.tr("Today") : root._dayName(dTimes[i]),
                code: root._wmoToWttr(dCodes[i]),
                hi: (Math.round(dHi[i] ?? 0)) + tUnit2, lo: (Math.round(dLo[i] ?? 0)) + tUnit2,
                hiVal: dHi[i], loVal: dLo[i]
            })
        }
        result.forecast = forecast
        if (forecast.length > 0) { result.tempMax = forecast[0].hi; result.tempMin = forecast[0].lo }

        // Hourly forecast — upcoming slots from now
        const hTimes = apiData?.hourly?.time ?? []
        const hTemps = apiData?.hourly?.temperature_2m ?? []
        const hCodes = apiData?.hourly?.weather_code ?? []
        const nowMs = new Date().getTime()
        let hourly = []
        for (let i = 0; i < hTimes.length && hourly.length < 8; i++) {
            const t = new Date(hTimes[i])
            if (isNaN(t.getTime()) || t.getTime() < nowMs - 3600000) continue
            const hour = t.getHours()
            hourly.push({
                label: Qt.formatTime(t, "hh:mm"),
                temp: Math.round(hTemps[i] ?? 0) + "°",
                code: root._wmoToWttr(hCodes[i]),
                isNight: hour < 6 || hour >= 19
            })
        }
        result.hourly = hourly

        result.lastRefresh = Qt.formatTime(new Date(), "hh:mm")
        root.data = result
        root._stamp()
        console.info("[Weather] Updated via Open-Meteo:", result.temp, root.redactedLogCity(result.city))
        root.fetchAirQuality()
    }

    function fetchWeatherFallback(): void {
        const lat = root.location.lat
        const lon = root.location.lon
        if ((lat === 0 && lon === 0) || openMeteoFetcher.running) {
            retryTimer.start()
            return
        }

        const tempUnit = root.useUSCS ? "fahrenheit" : "celsius"
        const windUnit = root.useUSCS ? "mph" : "kmh"
        const precipUnit = root.useUSCS ? "inch" : "mm"
        const visUnit = root.useUSCS ? "mile" : "km"
        const url = "https://api.open-meteo.com/v1/forecast?latitude=" + lat
            + "&longitude=" + lon
            + "&current=temperature_2m,relative_humidity_2m,apparent_temperature,precipitation,pressure_msl,wind_speed_10m,wind_direction_10m,weather_code,visibility"
            + "&hourly=temperature_2m,weather_code"
            + "&daily=sunrise,sunset,weather_code,temperature_2m_max,temperature_2m_min"
            + "&forecast_days=7"
            + "&timezone=auto"
            + "&temperature_unit=" + tempUnit
            + "&wind_speed_unit=" + windUnit
            + "&precipitation_unit=" + precipUnit
            + "&visibility_unit=" + visUnit

        openMeteoFetcher.command = ["curl", "-s", "--max-time", "15", url]
        openMeteoFetcher.running = true
    }

    // Air quality — separate Open-Meteo endpoint. Best-effort: requires
    // coordinates, never blocks weather, never feeds the weather retry loop.
    function fetchAirQuality(): void {
        const lat = root.location.lat
        const lon = root.location.lon
        if ((lat === 0 && lon === 0) || airQualityFetcher.running) return

        const url = "https://air-quality-api.open-meteo.com/v1/air-quality?latitude=" + lat
            + "&longitude=" + lon
            + "&current=european_aqi,us_aqi,pm10,pm2_5,ozone"
            + "&timezone=auto"

        airQualityFetcher.command = ["curl", "-s", "--max-time", "15", url]
        airQualityFetcher.running = true
    }

    function _markAqiUnavailable(): void {
        root.airQuality = Object.assign({}, root.airQuality, { available: false })
    }

    function refineAirQuality(apiData): void {
        const current = apiData?.current
        if (!current) { root._markAqiUnavailable(); return }

        const units = apiData?.current_units ?? {}
        const usMode = root.useUSCS
        const aqiVal = usMode ? current.us_aqi : current.european_aqi
        if (aqiVal === undefined || aqiVal === null) { root._markAqiUnavailable(); return }

        const pmUnit = units.pm2_5 ?? "µg/m³"
        root.airQuality = {
            available: true,
            aqi: String(Math.round(aqiVal)),
            scale: usMode ? "US AQI" : "EAQI",
            label: usMode ? root._usAqiLabel(aqiVal) : root._euAqiLabel(aqiVal),
            pm25: (current.pm2_5 ?? "--") + " " + pmUnit,
            pm10: (current.pm10 ?? "--") + " " + (units.pm10 ?? pmUnit),
            ozone: (current.ozone ?? "--") + " " + (units.ozone ?? pmUnit)
        }
        console.info("[Weather] Air quality updated:", root.airQuality.aqi, root.airQuality.scale)
    }

    // Resolve location: manual coords > manual city > GPS > IP auto-detect
    function resolveLocation(): void {
        if (!Network.online) return;
        if (gpsLocator.running || ipLocator.running || fallbackLocator.running
                || forwardGeocoder.running || reverseGeocoder.running || fetcher.running) {
            return;
        }

        if (root.hasManualCoords) {
            // User provided exact coordinates — reverse geocode for display name
            console.info("[Weather] Using manual coordinates:", root.redactedLogCoordinates(root.configLat, root.configLon));
            root.location = {
                valid: true,
                lat: root.configLat,
                lon: root.configLon,
                name: root.configCity || ""
            };
            if (!root.configCity) {
                // Reverse geocode to get a nice city name
                reverseGeocoder.command = ["curl", "-s", "--max-time", "10",
                    "https://nominatim.openstreetmap.org/reverse?format=json&lat=" + root.configLat + "&lon=" + root.configLon + "&zoom=10&accept-language=" + root.placeLanguage];
                reverseGeocoder.running = true;
            } else {
                root.fetchWeather();
            }
            return;
        }

        if (root.hasManualCity) {
            // User provided city name — forward geocode for coordinates + validated name
            console.info("[Weather] Using manual city:", root.redactedLogLocationName(root.configCity));
            const q = encodeURIComponent(root.configCity);
            forwardGeocoder.command = ["curl", "-s", "--max-time", "10",
                "https://nominatim.openstreetmap.org/search?format=jsonv2&q=" + q + "&limit=5&addressdetails=1&accept-language=" + root.placeLanguage];
            forwardGeocoder.running = true;
            return;
        }

        if (root.enableGPS) {
            console.info("[Weather] Trying GPS via geoclue...");
            gpsLocator.running = true;
            return;
        }

        // Auto-detect from IP
        getLocation();
    }

    // Step 1: Get location from IP (primary method)
    function getLocation(): void {
        if (ipLocator.running) return;
        console.info("[Weather] Getting location from IP...");
        ipLocator.running = true;
    }

    // Step 2: Fetch weather using coordinates (precise) or city name (fallback)
    function fetchWeather(): void {
        if (!root.location.valid || fetcher.running) return;

        // Skip primary provider (wttr.in) if it has failed repeatedly — go straight to Open-Meteo
        if (root._primaryFailCount >= 3 && Date.now() < root._primaryFailUntil) {
            root.fetchWeatherFallback();
            return;
        }
        
        let query;
        if (root.location.lat !== 0 || root.location.lon !== 0) {
            query = root.location.lat + "," + root.location.lon;
        } else {
            query = encodeURIComponent(root.location.name.split(',')[0].trim());
        }
        // The place name comes from the web (geocoder, IP lookup): curl gets the URL as an argument, no shell.
        fetcher.command = ["curl", "-s", "--max-time", "15", "https://wttr.in/" + query + "?format=j1"];
        fetcher.running = true;
    }

    function hasRunningRequests(): bool {
        return gpsLocator.running || ipLocator.running || fallbackLocator.running
            || forwardGeocoder.running || reverseGeocoder.running
            || fetcher.running || openMeteoFetcher.running;
    }

    // Epoch ms of the last successful refresh; kept across restarts through the cache.
    property double lastUpdated: 0
    readonly property bool hasData: lastUpdated > 0
    // Shown data that is not current: no internet, or older than two refresh intervals.
    readonly property bool stale: hasData && (!Network.online || (_clockTick, Date.now() - lastUpdated > 2 * Math.max(root.fetchInterval, 600000)))

    // When the shown data was fetched: the time today, the weekday and time before that.
    readonly property string updatedLabel: {
        root._clockTick
        if (!root.hasData) return "--:--"
        const then = new Date(root.lastUpdated)
        const time = Qt.formatTime(then, "hh:mm")
        return then.toDateString() === new Date().toDateString() ? time : Translation.locale.toString(then, "ddd") + " " + time
    }

    function _stamp(): void {
        root.lastUpdated = Date.now()
        weatherCache.setText(JSON.stringify({ savedAt: root.lastUpdated, data: root.data }))
    }

    FileView {
        id: weatherCache
        path: Directories.weatherCachePath
        printErrors: false
        onLoaded: {
            if (root.hasData) return
            try {
                const cached = JSON.parse(weatherCache.text())
                if (!cached?.data || !(cached.savedAt > 0) || Date.now() - cached.savedAt > 3 * 86400000) return
                root.data = cached.data
                root.lastUpdated = cached.savedAt
            } catch (e) {}
        }
        onLoadFailed: error => {}
    }

    Connections {
        target: Network
        function onOnlineChanged() {
            if (!Network.online || !root.enabled || !root._initialized) return
            root._retryCount = 0
            if (!root.hasData || root.stale) root.getData()
        }
    }

    function getData(): void {
        if (!Network.online) return;
        if (root.location.valid) {
            fetchWeather();
        } else {
            resolveLocation();
        }
    }

    // Force refresh (useful for settings UI "refresh now" button)
    function forceRefresh(): void {
        console.info("[Weather] Force refresh requested");
        root._forceRefreshPending = false;
        root.location = { valid: false, lat: 0, lon: 0, name: "" };
        root._retryCount = 0;
        root._emptyResponseCount = 0;
        root._primaryFailCount = 0;
        root._primaryFailUntil = 0;
        root._markAqiUnavailable();
        if (root.hasRunningRequests()) {
            root._forceRefreshPending = true;
            pendingForceRefreshTimer.restart();
            return;
        }
        resolveLocation();
    }

    // Retry timer for when network isn't ready at startup
    property int _retryCount: 0
    property int _emptyResponseCount: 0
    // Track consecutive primary provider failures to skip it after repeated timeouts
    property int _primaryFailCount: 0
    property double _primaryFailUntil: 0  // timestamp (ms) until which primary is skipped
    property bool _forceRefreshPending: false
    Timer {
        id: retryTimer
        // Exponential backoff: 5s, 10s, 20s, 40s, 80s
        interval: Math.min(5000 * Math.pow(2, root._retryCount), 80000)
        repeat: false
        onTriggered: {
            if (root._retryCount < 5 && Network.online) {
                root._retryCount++;
                console.info("[Weather] Retry attempt", root._retryCount);
                if (!root.location.valid) {
                    root.resolveLocation();
                } else {
                    // Location is valid but weather fetch failed — retry weather directly
                    root.fetchWeather();
                }
            }
        }
    }

    Timer {
        id: pendingForceRefreshTimer
        interval: 350
        repeat: true
        onTriggered: {
            if (!root._forceRefreshPending) {
                pendingForceRefreshTimer.stop();
                return;
            }
            if (root.hasRunningRequests())
                return;
            root._forceRefreshPending = false;
            pendingForceRefreshTimer.stop();
            root.resolveLocation();
        }
    }

    // Debounce timer for manual location changes (wait for user to finish typing)
    Timer {
        id: locationDebounceTimer
        interval: 1500  // 1.5s after last keystroke
        repeat: false
        onTriggered: {
            root._lastCity = root.configCity;
            root._lastLat = root.configLat;
            root._lastLon = root.configLon;
            root.location = { valid: false, lat: 0, lon: 0, name: "" };
            root.resolveLocation();
        }
    }

    property bool _initialized: false

    // Defer initial weather fetch to avoid network bursts during shell startup.
    // Panels render in the first ~1s; this keeps CPU/IO free for the critical path.
    Timer {
        id: startupDelayTimer
        interval: 3000
        repeat: false
        onTriggered: {
            if (root.enabled && Config.ready && !root._initialized) {
                root._initialized = true
                root._retryCount = 0
                root.location = { valid: false, lat: 0, lon: 0, name: "" }
                root.resolveLocation()
            }
        }
    }

    onEnabledChanged: {
        if (enabled && Config.ready && !root._initialized) {
            startupDelayTimer.restart()
        }
    }
    onUseUSCSChanged: {
        if (root.location.valid) fetchWeather();
    }

    // Re-resolve when manual location config changes (debounced)
    property string _lastCity: ""
    property real _lastLat: 0
    property real _lastLon: 0

    onConfigCityChanged: {
        if (!Config.ready || !root.enabled || !root._initialized) return;
        if (root.configCity === root._lastCity) return;
        locationDebounceTimer.restart();
    }
    onConfigLatChanged: {
        if (!Config.ready || !root.enabled || !root._initialized) return;
        if (root.configLat === root._lastLat) return;
        if (root.hasManualCoords) locationDebounceTimer.restart();
    }
    onConfigLonChanged: {
        if (!Config.ready || !root.enabled || !root._initialized) return;
        if (root.configLon === root._lastLon) return;
        if (root.hasManualCoords) locationDebounceTimer.restart();
    }

    Connections {
        target: Config
        function onReadyChanged() {
            if (Config.ready && root.enabled && !root._initialized) {
                startupDelayTimer.restart()
            }
        }
    }

    // Forward geocoder: city name → coordinates + validated name
    Process {
        id: forwardGeocoder
        command: ["curl", "-s", "--max-time", "10", ""]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.length === 0) {
                    console.warn("[Weather] Forward geocode empty, falling back to city name");
                    root.location = { valid: true, lat: 0, lon: 0, name: root.configCity };
                    root.fetchWeather();
                    return;
                }
                try {
                    const results = JSON.parse(text);
                    if (Array.isArray(results) && results.length > 0) {
                        const queryLower = root.configCity.toLowerCase().trim();
                        let best = results[0];
                        let bestScore = -1;

                        for (let i = 0; i < results.length; i++) {
                            const r = results[i];
                            const type = String(r?.type ?? "").toLowerCase();
                            const cls = String(r?.class ?? "").toLowerCase();
                            const name = String(r?.name ?? r?.display_name ?? "").toLowerCase();
                            const cityLike = ["city", "town", "village", "municipality", "hamlet", "suburb", "county", "administrative"];

                            let score = 0;
                            if (name === queryLower) score += 5;
                            else if (name.startsWith(queryLower)) score += 4;
                            else if (name.includes(queryLower)) score += 3;
                            if (cityLike.includes(type)) score += 2;
                            if (cls === "boundary" || cls === "place") score += 1;

                            if (score > bestScore) {
                                bestScore = score;
                                best = r;
                            }
                        }

                        const lat = parseFloat(best.lat);
                        const lon = parseFloat(best.lon);
                        let displayName = root.configCity;
                        const addr = best.address ?? {};
                        const city = addr.city || addr.town || addr.village || addr.municipality || addr.county || "";
                        const state = addr.state || addr.region || "";
                        const country = addr.country || "";
                        if (city && state) displayName = city + ", " + state;
                        else if (city && country) displayName = city + ", " + country;
                        else if (best.display_name) {
                            const parts = best.display_name.split(",").map(s => s.trim());
                            displayName = parts.length > 2 ? parts[0] + ", " + parts[parts.length - 1] : parts.join(", ");
                        }

                        root.location = {
                            valid: true, lat: lat, lon: lon, name: displayName,
                            countryCode: String(addr.country_code ?? "").toLowerCase()
                        };
                        console.info(
                            "[Weather] Geocoded:",
                            root.redactedLogLocationName(root.configCity),
                            "→",
                            root.redactedLogLocationName(displayName),
                            "(",
                            root.redactedLogCoordinates(lat, lon),
                            ")"
                        );
                        root.fetchWeather();
                    } else {
                        console.warn("[Weather] No geocode results for:", root.configCity);
                        root.location = { valid: true, lat: 0, lon: 0, name: root.configCity };
                        root.fetchWeather();
                    }
                } catch (e) {
                    console.error("[Weather] Geocode parse error:", e.message);
                    root.location = { valid: true, lat: 0, lon: 0, name: root.configCity };
                    root.fetchWeather();
                }
            }
        }
    }

    // Reverse geocoder: coordinates → city name
    Process {
        id: reverseGeocoder
        command: ["curl", "-s", "--max-time", "10", ""]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.length === 0) {
                    root.fetchWeather();
                    return;
                }
                try {
                    const data = JSON.parse(text);
                    const addr = data.address;
                    if (addr) {
                        const city = addr.city || addr.town || addr.village || addr.municipality || "";
                        const state = addr.state || addr.region || "";
                        const name = city + (state ? `, ${state}` : "");
                        if (name) {
                            root.location = {
                                valid: true,
                                lat: root.location.lat,
                                lon: root.location.lon,
                                name: name,
                                countryCode: String(addr.country_code ?? "").toLowerCase()
                            };
                            // Save the resolved name back to config for display
                            console.info("[Weather] Reverse geocoded:", root.redactedLogLocationName(name));
                        }
                    }
                } catch (e) {
                    console.warn("[Weather] Reverse geocode error:", e.message);
                }
                root.fetchWeather();
            }
        }
    }

    // GPS via geoclue (where-am-i command)
    Process {
        id: gpsLocator
        property bool _handledFallback: false
        command: ["bash", "-c", "where-am-i -t 10 2>/dev/null | grep -oP '(Latitude|Longitude):\\s*\\K[\\d.-]+' | head -2 | paste -sd' '"]
        onRunningChanged: if (running) _handledFallback = false
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim().length === 0) {
                    console.info("[Weather] GPS unavailable, using IP location");
                    gpsLocator._handledFallback = true;
                    root.getLocation();
                    return;
                }
                const parts = text.trim().split(/\s+/);
                if (parts.length >= 2) {
                    const lat = parseFloat(parts[0]);
                    const lon = parseFloat(parts[1]);
                    if (!isNaN(lat) && !isNaN(lon)) {
                        root.location = { valid: true, lat: lat, lon: lon, name: "" };
                        console.info("[Weather] GPS location:", root.redactedLogCoordinates(lat, lon));
                        // Reverse geocode for display name
                        reverseGeocoder.command = ["curl", "-s", "--max-time", "10",
                            "https://nominatim.openstreetmap.org/reverse?format=json&lat=" + lat + "&lon=" + lon + "&zoom=10&accept-language=" + root.placeLanguage];
                        reverseGeocoder.running = true;
                        return;
                    }
                }
                console.warn("[Weather] GPS parse failed, falling back to IP");
                gpsLocator._handledFallback = true;
                root.getLocation();
            }
        }
        onExited: (code) => {
            if (code !== 0 && !root.location.valid && !gpsLocator._handledFallback) {
                console.info("[Weather] GPS unavailable (code " + code + "), using IP location");
                gpsLocator._handledFallback = true;
                root.getLocation();
            }
        }
    }

    // IP geolocation (ip-api.com - accurate)
    Process {
        id: ipLocator
        command: ["curl", "-s", "--max-time", "10", "http://ip-api.com/json/?fields=lat,lon,city,regionName,countryCode"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.length === 0) {
                    console.warn("[Weather] IP location empty, trying fallback");
                    fallbackLocator.running = true;
                    return;
                }
                try {
                    const data = JSON.parse(text);
                    if (data.lat && data.lon) {
                        root.location = {
                            valid: true,
                            lat: data.lat,
                            lon: data.lon,
                            name: data.city + (data.regionName ? `, ${data.regionName}` : ""),
                            countryCode: String(data.countryCode ?? "").toLowerCase()
                        };
                        console.info("[Weather] Location:", root.redactedLogLocationName(root.location.name));
                        root.fetchWeather();
                    } else {
                        fallbackLocator.running = true;
                    }
                } catch (e) {
                    console.error("[Weather] IP location error:", e.message);
                    fallbackLocator.running = true;
                }
            }
        }
        onExited: (code) => {
            if (code !== 0) {
                console.warn("[Weather] IP location failed, trying fallback");
                fallbackLocator.running = true;
            }
        }
    }

    // Fallback: ipwho.is
    Process {
        id: fallbackLocator
        command: ["curl", "-s", "--max-time", "10", "https://ipwho.is/"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.length === 0) return;
                try {
                    const data = JSON.parse(text);
                    if (data.latitude && data.longitude) {
                        root.location = {
                            valid: true,
                            lat: data.latitude,
                            lon: data.longitude,
                            name: data.city + (data.region ? `, ${data.region}` : "")
                        };
                        console.info("[Weather] Location (fallback):", root.location.name);
                        root.fetchWeather();
                    } else {
                        // Both methods failed, schedule retry
                        retryTimer.start();
                    }
                } catch (e) {
                    console.error("[Weather] Fallback location error:", e.message);
                    retryTimer.start();
                }
            }
        }
        onExited: (code) => {
            // If fallback also fails, schedule retry
            if (code !== 0 && !root.location.valid) {
                retryTimer.start();
            }
        }
    }

    // Weather fetcher
    Process {
        id: fetcher
        // Guard: prevent double fallback invocation from both onStreamFinished and onExited
        property bool _fallbackTriggered: false
        command: ["bash", "-c", ""]
        onRunningChanged: if (running) _fallbackTriggered = false
        stdout: StdioCollector {
            onStreamFinished: {
                const payload = text.trim();
                if (payload.length === 0) {
                    root._emptyResponseCount++;
                    if (root._emptyResponseCount >= 3) {
                        console.warn("[Weather] Empty response (x" + root._emptyResponseCount + "), retrying");
                    } else {
                        console.info("[Weather] Empty response, retrying");
                    }
                    if (!fetcher._fallbackTriggered) {
                        fetcher._fallbackTriggered = true;
                        root._primaryFailCount++;
                        root._primaryFailUntil = Date.now() + 30 * 60 * 1000; // Skip primary for 30min after 3 fails
                        root.fetchWeatherFallback();
                    }
                    return;
                }

                if (!(payload.startsWith("{") || payload.startsWith("["))) {
                    root._emptyResponseCount++;
                    if (root._emptyResponseCount >= 3) {
                        console.warn("[Weather] Non-JSON weather response, retrying");
                    } else {
                        console.info("[Weather] Transient weather response, retrying");
                    }
                    if (!fetcher._fallbackTriggered) {
                        fetcher._fallbackTriggered = true;
                        root._primaryFailCount++;
                        root._primaryFailUntil = Date.now() + 30 * 60 * 1000;
                        root.fetchWeatherFallback();
                    }
                    return;
                }

                try {
                    const parsed = JSON.parse(payload);
                    const weatherPayload = parsed?.data ?? parsed ?? {}
                    const normalized = {
                        current: weatherPayload?.current ?? weatherPayload?.current_condition?.[0],
                        astronomy: weatherPayload?.astronomy ?? weatherPayload?.weather?.[0]?.astronomy?.[0],
                        weather: weatherPayload?.weather
                    }
                    root.refineData(normalized);
                    root._emptyResponseCount = 0;
                    root._primaryFailCount = 0; // Reset on success
                } catch (e) {
                    root._emptyResponseCount++;
                    if (root._emptyResponseCount >= 3) {
                        console.warn("[Weather] Parse error:", e.message);
                    } else {
                        console.info("[Weather] Parse error, retrying");
                    }
                    if (!fetcher._fallbackTriggered) {
                        fetcher._fallbackTriggered = true;
                        root._primaryFailCount++;
                        root._primaryFailUntil = Date.now() + 30 * 60 * 1000;
                        root.fetchWeatherFallback();
                    }
                }
            }
        }
        onExited: (code) => {
            if (code !== 0 && !fetcher._fallbackTriggered) {
                fetcher._fallbackTriggered = true;
                root._primaryFailCount++;
                root._primaryFailUntil = Date.now() + 30 * 60 * 1000;
                console.warn("[Weather] Primary provider failed, switching fallback. code:", code);
                root.fetchWeatherFallback();
            }
        }
    }

    Process {
        id: openMeteoFetcher
        command: ["curl", "-s", "--max-time", "15", ""]
        stdout: StdioCollector {
            onStreamFinished: {
                const payload = text.trim()
                if (payload.length === 0) {
                    retryTimer.start()
                    return
                }
                try {
                    root.refineOpenMeteoData(JSON.parse(payload))
                    root._emptyResponseCount = 0
                } catch (e) {
                    console.warn("[Weather] Open-Meteo parse error:", e.message)
                    retryTimer.start()
                }
            }
        }
        onExited: (code) => {
            if (code !== 0) {
                console.warn("[Weather] Open-Meteo fetch failed, code:", code)
                retryTimer.start()
            }
        }
    }

    // Air quality fetcher — failures are non-fatal and never touch retryTimer
    // (so a flaky AQI endpoint can't disturb the working weather loop).
    Process {
        id: airQualityFetcher
        command: ["curl", "-s", "--max-time", "15", ""]
        stdout: StdioCollector {
            onStreamFinished: {
                const payload = text.trim()
                if (payload.length === 0 || !payload.startsWith("{")) {
                    root._markAqiUnavailable()
                    return
                }
                try {
                    root.refineAirQuality(JSON.parse(payload))
                } catch (e) {
                    console.info("[Weather] Air quality parse error (non-fatal)")
                    root._markAqiUnavailable()
                }
            }
        }
        onExited: (code) => {
            if (code !== 0) {
                console.info("[Weather] Air quality fetch failed (non-fatal), code:", code)
                root._markAqiUnavailable()
            }
        }
    }

    Timer {
        id: fetchTimer
        running: root.enabled && Config.ready && root._initialized
        repeat: true
        interval: root.fetchInterval > 0 ? root.fetchInterval : 600000
        onTriggered: root.getData()
        onRunningChanged: {
            if (running) Qt.callLater(() => root.getData())
        }
    }
}
