import XCTest
@testable import NotchCore

final class WeatherTests: XCTestCase {
    func testParsesForecast() throws {
        let json = """
        {"current":{"time":"2026-12-15T16:45","temperature_2m":13.0,"apparent_temperature":9.9,"weather_code":3,"is_day":0},
         "daily":{"time":["2026-12-15"],"temperature_2m_max":[13.8],"temperature_2m_min":[12.0],"precipitation_probability_max":[20]}}
        """
        let r = try XCTUnwrap(WeatherReport.parse(Data(json.utf8)))
        XCTAssertEqual(r.temperature, 13)
        XCTAssertEqual(r.feelsLike, 9.9)
        XCTAssertFalse(r.isDay)
        XCTAssertEqual(r.high, 13.8)
        XCTAssertEqual(r.low, 12)
        XCTAssertEqual(r.rainChance, 20)
        XCTAssertEqual(r.condition, "Overcast")
        XCTAssertEqual(r.symbol, "cloud.fill")
    }

    func testMissingFieldsFail() {
        XCTAssertNil(WeatherReport.parse(Data(#"{"current":{"temperature_2m":1}}"#.utf8)))
        XCTAssertNil(WeatherReport.parse(Data("not json".utf8)))
    }

    func testRainChanceIsOptional() {
        let json = #"{"current":{"temperature_2m":5,"weather_code":0,"is_day":1},"daily":{"temperature_2m_max":[7],"temperature_2m_min":[1],"precipitation_probability_max":[null]}}"#
        let r = WeatherReport.parse(Data(json.utf8))
        XCTAssertNotNil(r)
        XCTAssertNil(r?.rainChance)
        XCTAssertEqual(r?.symbol, "sun.max.fill")
    }

    func testSymbolsFollowDayAndNight() {
        XCTAssertEqual(WeatherCode.symbol(0, isDay: false), "moon.stars.fill")
        XCTAssertEqual(WeatherCode.symbol(2, isDay: true), "cloud.sun.fill")
        XCTAssertEqual(WeatherCode.symbol(95, isDay: true), "cloud.bolt.rain.fill")
        XCTAssertEqual(WeatherCode.text(65), "Heavy rain")
    }

    func testUnits() {
        XCTAssertEqual(TemperatureUnit.celsius.format(12.6), "13°")
        XCTAssertEqual(TemperatureUnit.fahrenheit.format(0), "32°")
        XCTAssertEqual(TemperatureUnit.auto.format(100, locale: Locale(identifier: "en_US")), "212°")
        XCTAssertEqual(TemperatureUnit.auto.format(-0.4, locale: Locale(identifier: "en_GB")), "0°")
    }

    func testPlaces() {
        XCTAssertEqual(WeatherPlace.cityName(fromTimeZone: "Europe/London"), "London")
        XCTAssertEqual(WeatherPlace.cityName(fromTimeZone: "America/New_York"), "New York")
        XCTAssertNil(WeatherPlace.cityName(fromTimeZone: "UTC"))
        let json = #"{"results":[{"name":"London","latitude":51.5,"longitude":-0.12,"country":"United Kingdom","admin1":"England"},{"name":"Bad"}]}"#
        let places = WeatherPlace.parseSearch(Data(json.utf8))
        XCTAssertEqual(places.count, 1)
        XCTAssertEqual(places.first?.detail, "England, United Kingdom")
        XCTAssertEqual(WeatherPlace.parseSearch(Data("{}".utf8)), [])
    }
}
