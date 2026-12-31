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
        uv: "--",
        humidity: "--",
        sunrise: "--:--",
        sunset: "--:--",
        windDir: "N",
        wCode: "113",
        description: "",
        city: "",
        wind: "--",
        precip: "--",
        visib: "--",
        press: "--",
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

    // Use the current hourly slot, never the daily maximum or the measured amount.
    function probability(slot): string {
        const value = slot?.precipProbability
        return Number.isFinite(value) && value >= 0 && value <= 100 ? Math.round(value) + "%" : ""
    }
    readonly property string rainChance: root.enabled ? root.probability(root.data.hourly?.[0]) : ""
    readonly property string rainLabel: root.rainChance ? Translation.tr("Rain") + " " + root.rainChance : ""
    function withRain(label, compact = false): string {
        const chance = compact ? root.rainChance : root.rainLabel
        if (!chance) return label || ""
        return label ? label + " · " + chance : chance
    }

    function _localMinutes(): int {
        root._clockTick
        const now = new Date()
        if (!Number.isFinite(root.data.utcOffset)) return now.getHours() * 60 + now.getMinutes()
        const local = new Date(now.getTime() + root.data.utcOffset * 1000)
        return local.getUTCHours() * 60 + local.getUTCMinutes()
    }

    function isNightNow(): bool {
        if (typeof root.data.isNight === "boolean") return root.data.isNight
        const minutes = root._localMinutes()
        const rise = root._timeToMinutes(root.data.sunrise)
        const set = root._timeToMinutes(root.data.sunset)
        if (rise >= 0 && set > rise) return minutes < rise || minutes >= set
        return minutes < 360 || minutes >= 1080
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
        const nowMin = root._localMinutes()
        if (nowMin <= sr) return 0
        if (nowMin >= ss) return 1
        return (nowMin - sr) / (ss - sr)
    }
    readonly property string sunState: {
        root._clockTick
        const sr = root._timeToMinutes(root.data?.sunrise)
        const ss = root._timeToMinutes(root.data?.sunset)
        if (sr < 0 || ss <= sr) return root.isNightNow() ? "night" : "day"
        const nowMin = root._localMinutes()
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
        const temperature = root.useUSCS ? apiData?.current?.temp_F : apiData?.current?.temp_C
        if (!root._degrees(temperature, "") || !apiData.current.weatherCode)
            throw new Error("Incomplete wttr.in conditions")
        
        const current = apiData.current;
        const astro = apiData.astronomy;
        
        let result = {};
        result.uv = current.uvIndex ?? "--";
        result.humidity = (current.humidity ?? "--") + "%";
        result.sunrise = astro?.sunrise ?? "--:--";
        result.sunset = astro?.sunset ?? "--:--";
        result.windDir = current.winddir16Point ?? "N";
        result.wCode = current.weatherCode ?? "113";
        const localTime = String(current.localObsDateTime ?? "").split(" ").slice(1).join(" ")
        const minutes = root._timeToMinutes(localTime)
        const rise = root._timeToMinutes(result.sunrise)
        const set = root._timeToMinutes(result.sunset)
        const nowH = minutes >= 0 ? Math.floor(minutes / 60) : new Date().getHours()
        result.isNight = minutes >= 0 && rise >= 0 && set > rise
            ? minutes < rise || minutes >= set : nowH < 6 || nowH >= 18
        result.description = root.describeWeather(result.wCode, result.isNight)
        result.city = root.location.name || "Unknown";

        if (root.useUSCS) {
            result.temp = root._degrees(current.temp_F) + "°F";
            result.tempFeelsLike = root._degrees(current.FeelsLikeF, "--") + "°F";
            result.wind = (current.windspeedMiles ?? "--") + " mph";
            result.precip = (current.precipInches ?? "--") + " in";
            result.visib = (current.visibilityMiles ?? "--") + " mi";
            result.press = (current.pressureInches ?? "--") + " inHg";
        } else {
            result.temp = root._degrees(current.temp_C) + "°C";
            result.tempFeelsLike = root._degrees(current.FeelsLikeC, "--") + "°C";
            result.wind = (current.windspeedKmph ?? "--") + " km/h";
            result.precip = (current.precipMM ?? "--") + " mm";
            result.visib = (current.visibility ?? "--") + " km";
            result.press = (current.pressure ?? "--") + " hPa";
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
            const chances = (d.hourly ?? []).map(h => parseFloat(h.chanceofrain)).filter(n => n >= 0 && n <= 100)
            const code = d?.hourly?.[4]?.weatherCode ?? d?.hourly?.[0]?.weatherCode ?? "113"
            forecast.push({
                dayName: i === 0 ? Translation.tr("Today") : root._dayName(d.date),
                code: String(code),
                precipProbability: chances.length ? Math.max(...chances) : null,
                hi: root._degrees(hi, "--") + tUnit, lo: root._degrees(lo, "--") + tUnit,
                hiVal: parseFloat(hi), loVal: parseFloat(lo)
            })
        }
        result.forecast = forecast
        if (forecast.length > 0) { result.tempMax = forecast[0].hi; result.tempMin = forecast[0].lo }

        // Hourly: flatten today+tomorrow, keep upcoming 3-hourly slots
        let hourly = []
        for (let di = 0; di < Math.min(2, days.length); di++) {
            const hrs = days[di]?.hourly ?? []
            const sun = days[di]?.astronomy?.[0]
            const sr = root._timeToMinutes(sun?.sunrise)
            const ss = root._timeToMinutes(sun?.sunset)
            for (let hi2 = 0; hi2 < hrs.length; hi2++) {
                const h = hrs[hi2]
                const hour = Math.floor(parseInt(h.time ?? "0") / 100)
                if (di === 0 && hour + 3 <= nowH) continue
                hourly.push({
                    label: (hour < 10 ? "0" + hour : "" + hour) + ":00",
                    temp: root._degrees(uscs ? h.tempF : h.tempC, "--") + "°",
                    precipProbability: parseFloat(h.chanceofrain),
                    code: String(h.weatherCode ?? "113"),
                    isNight: sr >= 0 && ss > sr ? hour * 60 < sr || hour * 60 >= ss : hour < 6 || hour >= 19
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
            45: "248", 48: "260",
            51: "263", 53: "266", 55: "266", 56: "281", 57: "284",
            61: "293", 63: "299", 65: "302", 66: "311", 67: "314",
            71: "323", 73: "329", 75: "335", 77: "368",
            80: "353", 81: "356", 82: "359", 85: "368", 86: "371",
            95: "200", 96: "386", 99: "389"
        }
        return m[c] ?? ""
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
        if (!Number.isFinite(current?.temperature_2m) || !root._wmoToWttr(current.weather_code) || !current.time)
            throw new Error("Incomplete Open-Meteo conditions")

        const units = apiData?.current_units ?? {}
        const daily = apiData?.daily ?? {}
        const sunrise = daily?.sunrise?.[0] ?? ""
        const sunset = daily?.sunset?.[0] ?? ""

        let result = {}
        const us = root.useUSCS
        const tempUnit = units.temperature_2m ?? (us ? "°F" : "°C")
        result.utcOffset = apiData.utc_offset_seconds
        result.isNight = current.is_day === 0
        result.uv = root._degrees(current.uv_index, "--")
        result.humidity = root._degrees(current.relative_humidity_2m, "--") + "%"
        result.sunrise = sunrise.split("T")[1] ?? "--:--"
        result.sunset = sunset.split("T")[1] ?? "--:--"
        result.windDir = root._degToCompass(current.wind_direction_10m)
        result.wCode = root._wmoToWttr(current.weather_code)
        result.description = root.describeWeather(result.wCode, result.isNight)
        result.city = root.location.name || "Unknown"
        result.temp = Math.round(current.temperature_2m) + tempUnit
        result.tempFeelsLike = (Number.isFinite(current.apparent_temperature) ? Math.round(current.apparent_temperature) : "--") + tempUnit
        result.wind = root._degrees(current.wind_speed_10m, "--") + (us ? " mph" : " km/h")
        result.precip = root._degrees(current.precipitation, "--") + (us ? " in" : " mm")
        result.precipIntervalSeconds = current.interval
        // Open-Meteo returns metres or feet and always reports sea-level pressure in hPa.
        const metres = units.visibility === "ft" ? current.visibility * 0.3048 : current.visibility
        result.visib = Number.isFinite(current.visibility)
            ? (metres / (us ? 1609.344 : 1000)).toFixed(1) + (us ? " mi" : " km") : "--"
        result.press = !Number.isFinite(current.pressure_msl) ? "--"
            : us ? (current.pressure_msl / 33.86389).toFixed(2) + " inHg" : current.pressure_msl + " hPa"

        // Daily forecast
        const dCodes = daily?.weather_code ?? []
        const dHi = daily?.temperature_2m_max ?? []
        const dLo = daily?.temperature_2m_min ?? []
        const dTimes = daily?.time ?? []
        let forecast = []
        for (let i = 0; i < dTimes.length; i++) {
            if (!Number.isFinite(dHi[i]) || !Number.isFinite(dLo[i]) || !root._wmoToWttr(dCodes[i])) break
            forecast.push({
                dayName: i === 0 ? Translation.tr("Today") : root._dayName(dTimes[i]),
                code: root._wmoToWttr(dCodes[i]),
                hi: Math.round(dHi[i]) + tempUnit, lo: Math.round(dLo[i]) + tempUnit,
                precipProbability: daily.precipitation_probability_max?.[i] ?? null,
                hiVal: dHi[i], loVal: dLo[i]
            })
        }
        result.forecast = forecast
        if (forecast.length) { result.tempMax = forecast[0].hi; result.tempMin = forecast[0].lo }

        // Hourly forecast — upcoming slots from now
        const hTimes = apiData?.hourly?.time ?? []
        const hTemps = apiData?.hourly?.temperature_2m ?? []
        const hCodes = apiData?.hourly?.weather_code ?? []
        // Both timestamps are ISO local time at the forecast point, including the date.
        const currentHour = current.time.slice(0, 13)
        let hourly = []
        for (let i = 0; i < hTimes.length && hourly.length < 8; i++) {
            if (hTimes[i].slice(0, 13) < currentHour || !Number.isFinite(hTemps[i]) || !root._wmoToWttr(hCodes[i])) continue
            hourly.push({
                label: hTimes[i].slice(11, 16),
                temp: Math.round(hTemps[i]) + "°",
                code: root._wmoToWttr(hCodes[i]),
                precipProbability: apiData.hourly.precipitation_probability?.[i] ?? null,
                isNight: apiData.hourly.is_day?.[i] === 0
            })
        }
        result.hourly = hourly

        result.lastRefresh = Qt.formatTime(new Date(), "hh:mm")
        root.data = result
        root._stamp()
        console.info("[Weather] Updated via Open-Meteo:", result.temp, root.redactedLogCity(result.city))
        root.fetchAirQuality()
    }

    function fetchWeather(): void {
        if (!root.enabled || root._forceRefreshPending || !root.location.valid || fetcher.running || openMeteoFetcher.running) return
        const lat = root.location.lat
        const lon = root.location.lon
        if (lat === 0 && lon === 0) {
            root.fetchWttr()
            return
        }

        const tempUnit = root.useUSCS ? "fahrenheit" : "celsius"
        const windUnit = root.useUSCS ? "mph" : "kmh"
        const precipUnit = root.useUSCS ? "inch" : "mm"
        const url = "https://api.open-meteo.com/v1/forecast?latitude=" + lat
            + "&longitude=" + lon
            + "&current=temperature_2m,relative_humidity_2m,apparent_temperature,precipitation,pressure_msl,wind_speed_10m,wind_direction_10m,weather_code,visibility,uv_index,is_day"
            + "&hourly=temperature_2m,weather_code,is_day,precipitation_probability"
            + "&daily=sunrise,sunset,weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"
            + "&forecast_days=7"
            + "&timezone=auto"
            + "&temperature_unit=" + tempUnit
            + "&wind_speed_unit=" + windUnit
            + "&precipitation_unit=" + precipUnit

        // One lost connection is asked again here before the other provider's reading takes over.
        openMeteoFetcher.command = ["curl", "-fs", "--max-time", "8", "--retry", "1", "--retry-max-time", "20", url]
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
        if (!root.enabled || !Network.online || root._forceRefreshPending) return;
        if (gpsLocator.running || ipLocator.running
                || forwardGeocoder.running || reverseGeocoder.running || fetcher.running) {
            return;
        }

        if (root.hasManualCoords) {
            if (!root.validCoords(root.configLat, root.configLon)) return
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
                reverseGeocoder.command = ["curl", "-s", "-A", "iNiR/Weather (+https://inir.space)", "--max-time", "10",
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
            forwardGeocoder.command = ["curl", "-s", "-A", "iNiR/Weather (+https://inir.space)", "--max-time", "10",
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
        if (!root.enabled || root._forceRefreshPending || ipLocator.running) return;
        console.info("[Weather] Getting location from IP...");
        ipLocator.running = true;
    }

    // wttr.in also accepts a place name when geocoding failed. Keep region/country qualifiers.
    function fetchWttr(): void {
        if (!root.enabled || root._forceRefreshPending || !root.location.valid || fetcher.running) return
        const query = root.location.lat !== 0 || root.location.lon !== 0
            ? root.location.lat + "," + root.location.lon : encodeURIComponent(root.location.name.trim())
        fetcher.command = ["curl", "-fs", "--max-time", "15", "https://wttr.in/" + query + "?format=j1"]
        fetcher.running = true
    }

    function hasRunningRequests(): bool {
        return gpsLocator.running || ipLocator.running
            || forwardGeocoder.running || reverseGeocoder.running
            || fetcher.running || openMeteoFetcher.running || airQualityFetcher.running;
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
        retryTimer.stop()
        root._retryCount = 0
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
            if (!root.hasManualCoords && !root.hasManualCity) root.forceRefresh()
            else if (!root.hasData || root.stale) root.getData()
        }
    }

    function getData(): void {
        if (!root.enabled || !Network.online || root._forceRefreshPending) return;
        if (root.location.valid && (root.location.lat !== 0 || root.location.lon !== 0)) {
            fetchWeather();
        } else {
            resolveLocation();
        }
    }

    // Force refresh (useful for settings UI "refresh now" button)
    function forceRefresh(): void {
        console.info("[Weather] Force refresh requested");
        retryTimer.stop()
        root._forceRefreshPending = false;
        root.location = { valid: false, lat: 0, lon: 0, name: "" };
        root._retryCount = 0;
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
    property bool _forceRefreshPending: false
    Timer {
        id: retryTimer
        // Exponential backoff: 5s, 10s, 20s, 40s, 80s
        interval: Math.min(5000 * Math.pow(2, root._retryCount), 80000)
        repeat: false
        onTriggered: {
            if (root.enabled && root._retryCount < 5 && Network.online) {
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
            root.forceRefresh()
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
        if (!enabled) {
            retryTimer.stop()
            locationDebounceTimer.stop()
            root._initialized = false
        } else if (Config.ready && !root._initialized) {
            startupDelayTimer.restart()
        }
    }
    onUseUSCSChanged: {
        if (!root.enabled || !root._initialized) return
        if (root.location.valid && !root.hasRunningRequests()) root.fetchWeather()
        else root.forceRefresh()
    }

    function locationChangedByUser(): void {
        if (Config.ready && root.enabled && root._initialized) locationDebounceTimer.restart()
    }
    onConfigCityChanged: locationChangedByUser()
    onConfigLatChanged: locationChangedByUser()
    onConfigLonChanged: locationChangedByUser()
    onEnableGPSChanged: locationChangedByUser()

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
                if (!root.enabled || root._forceRefreshPending) return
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
                        if (!root.validCoords(lat, lon)) throw new Error("Invalid coordinates")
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
                        console.warn("[Weather] No geocode results");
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
                if (!root.enabled || root._forceRefreshPending) return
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
        command: ["bash", "-c", "LC_ALL=C where-am-i -t 10 2>/dev/null | grep -oP '(Latitude|Longitude):\\s*\\K[\\d.-]+' | head -2 | paste -sd' '"]
        onRunningChanged: if (running) _handledFallback = false
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.enabled || root._forceRefreshPending) return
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
                    if (root.validCoords(lat, lon)) {
                        root.location = { valid: true, lat: lat, lon: lon, name: "" };
                        console.info("[Weather] GPS location:", root.redactedLogCoordinates(lat, lon));
                        // Reverse geocode for display name
                        reverseGeocoder.command = ["curl", "-s", "-A", "iNiR/Weather (+https://inir.space)", "--max-time", "10",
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

    function validCoords(lat, lon): bool {
        return Number.isFinite(lat) && Number.isFinite(lon) && Math.abs(lat) <= 90 && Math.abs(lon) <= 180
            && (lat !== 0 || lon !== 0)
    }

    // Avoid sending location lookups over cleartext HTTP.
    Process {
        id: ipLocator
        command: ["curl", "-fs", "--max-time", "10", "https://ipwho.is/"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.enabled || root._forceRefreshPending) return
                try {
                    const data = JSON.parse(text)
                    if (data.success === false || !root.validCoords(data.latitude, data.longitude))
                        throw new Error("Invalid location")
                    root.location = {
                        valid: true, lat: data.latitude, lon: data.longitude,
                        name: [data.city, data.region].filter(Boolean).join(", "),
                        countryCode: String(data.country_code ?? "").toLowerCase()
                    }
                    root.fetchWeather()
                } catch (e) {
                    console.warn("[Weather] IP location unavailable")
                    retryTimer.start()
                }
            }
        }
    }

    // StdioCollector finishes even for an empty curl response. Handle failure once.
    Process {
        id: openMeteoFetcher
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.enabled || root._forceRefreshPending) return
                try {
                    root.refineOpenMeteoData(JSON.parse(text))
                } catch (e) {
                    console.info("[Weather] Open-Meteo unavailable, trying wttr.in")
                    root.fetchWttr()
                }
            }
        }
    }

    Process {
        id: fetcher
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.enabled || root._forceRefreshPending) return
                try {
                    const parsed = JSON.parse(text)
                    const payload = parsed.data ?? parsed
                    root.refineData({
                        current: payload.current ?? payload.current_condition?.[0],
                        astronomy: payload.astronomy ?? payload.weather?.[0]?.astronomy?.[0],
                        weather: payload.weather
                    })
                } catch (e) {
                    console.warn("[Weather] Weather providers unavailable")
                    retryTimer.start()
                }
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
                if (!root.enabled || root._forceRefreshPending) return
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
