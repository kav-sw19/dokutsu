import Foundation

/// Today's weather from Open-Meteo (free, no key): now, today's high and low, and the chance of rain.
public struct WeatherReport: Equatable, Sendable {
    public var temperature: Double
    public var feelsLike: Double
    public var code: Int
    public var isDay: Bool
    public var high: Double
    public var low: Double
    public var rainChance: Int?

    public init(temperature: Double, feelsLike: Double, code: Int, isDay: Bool, high: Double, low: Double, rainChance: Int?) {
        self.temperature = temperature
        self.feelsLike = feelsLike
        self.code = code
        self.isDay = isDay
        self.high = high
        self.low = low
        self.rainChance = rainChance
    }

    public var condition: String { WeatherCode.text(code) }
    public var symbol: String { WeatherCode.symbol(code, isDay: isDay) }

    /// Parses the forecast endpoint's JSON (current + daily, one day). Temperatures in °C.
    public static func parse(_ data: Data) -> WeatherReport? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let current = root["current"] as? [String: Any],
              let daily = root["daily"] as? [String: Any],
              let temp = (current["temperature_2m"] as? NSNumber)?.doubleValue,
              let code = (current["weather_code"] as? NSNumber)?.intValue,
              let high = ((daily["temperature_2m_max"] as? [Any])?.first as? NSNumber)?.doubleValue,
              let low = ((daily["temperature_2m_min"] as? [Any])?.first as? NSNumber)?.doubleValue
        else { return nil }
        return WeatherReport(
            temperature: temp,
            feelsLike: (current["apparent_temperature"] as? NSNumber)?.doubleValue ?? temp,
            code: code,
            isDay: ((current["is_day"] as? NSNumber)?.intValue ?? 1) == 1,
            high: high, low: low,
            rainChance: ((daily["precipitation_probability_max"] as? [Any])?.first as? NSNumber)?.intValue)
    }

    public static func url(latitude: Double, longitude: Double) -> URL {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.3f", latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.3f", longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,weather_code,is_day"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
            URLQueryItem(name: "forecast_days", value: "1"),
            URLQueryItem(name: "timezone", value: "auto"),
        ]
        return c.url!
    }
}

/// A place to show the weather for.
public struct WeatherPlace: Codable, Hashable, Sendable {
    public var name: String
    public var detail: String
    public var latitude: Double
    public var longitude: Double

    public init(name: String, detail: String, latitude: Double, longitude: Double) {
        self.name = name
        self.detail = detail
        self.latitude = latitude
        self.longitude = longitude
    }

    /// Parses Open-Meteo's geocoding results.
    public static func parseSearch(_ data: Data) -> [WeatherPlace] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = root["results"] as? [[String: Any]] else { return [] }
        return results.compactMap { r in
            guard let name = r["name"] as? String,
                  let lat = (r["latitude"] as? NSNumber)?.doubleValue,
                  let lon = (r["longitude"] as? NSNumber)?.doubleValue else { return nil }
            let detail = [r["admin1"] as? String, r["country"] as? String].compactMap { $0 }.joined(separator: ", ")
            return WeatherPlace(name: name, detail: detail, latitude: lat, longitude: lon)
        }
    }

    public static func searchURL(_ query: String) -> URL {
        var c = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        c.queryItems = [URLQueryItem(name: "name", value: query), URLQueryItem(name: "count", value: "6"),
                        URLQueryItem(name: "language", value: "en"), URLQueryItem(name: "format", value: "json")]
        return c.url!
    }

    /// A first guess with no permission needed: the city in the Mac's time zone ("Europe/London" → "London").
    public static func cityName(fromTimeZone identifier: String) -> String? {
        guard let last = identifier.split(separator: "/").last, identifier.contains("/") else { return nil }
        return last.replacingOccurrences(of: "_", with: " ")
    }
}

public enum TemperatureUnit: String, CaseIterable, Sendable {
    case auto, celsius, fahrenheit

    /// Whole degrees in the chosen unit; auto follows the Mac's region.
    public func format(_ celsius: Double, locale: Locale = .current) -> String {
        let fahrenheit: Bool = switch self {
        case .celsius: false
        case .fahrenheit: true
        case .auto: locale.measurementSystem == .us
        }
        let value = fahrenheit ? celsius * 9 / 5 + 32 : celsius
        return "\(Int(value.rounded()))°"
    }
}

/// WMO weather codes, as Open-Meteo returns them.
public enum WeatherCode {
    public static func text(_ code: Int) -> String {
        switch code {
        case 0: "Clear"
        case 1: "Mostly clear"
        case 2: "Partly cloudy"
        case 3: "Overcast"
        case 45, 48: "Fog"
        case 51, 53, 55: "Drizzle"
        case 56, 57: "Freezing drizzle"
        case 61, 63: "Rain"
        case 65: "Heavy rain"
        case 66, 67: "Freezing rain"
        case 71, 73: "Snow"
        case 75: "Heavy snow"
        case 77: "Snow grains"
        case 80, 81: "Showers"
        case 82: "Heavy showers"
        case 85, 86: "Snow showers"
        case 95: "Thunderstorm"
        case 96, 99: "Thunderstorm, hail"
        default: "—"
        }
    }

    public static func symbol(_ code: Int, isDay: Bool) -> String {
        switch code {
        case 0: isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51, 53, 55, 56, 57: "cloud.drizzle.fill"
        case 61, 63, 66, 67: "cloud.rain.fill"
        case 65, 82: "cloud.heavyrain.fill"
        case 80, 81: isDay ? "cloud.sun.rain.fill" : "cloud.moon.rain.fill"
        case 71, 73, 75, 77, 85, 86: "cloud.snow.fill"
        case 95, 96, 99: "cloud.bolt.rain.fill"
        default: "cloud.fill"
        }
    }
}
