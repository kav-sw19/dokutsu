import Foundation
import NotchCore
import SwiftUI

/// Today's weather for one place. Fetched only when the Home tab shows it and the last report is over
/// 30 minutes old, so there's nothing running in the background.
final class WeatherMonitor: ObservableObject {
    static let shared = WeatherMonitor()
    @Published private(set) var report: WeatherReport?
    @Published private(set) var place: WeatherPlace?
    @Published private(set) var failed = false
    private var fetched = Date.distantPast
    private var loading = false
    private let settings = Settings.shared

    func refreshIfStale() {
        guard !loading, Date().timeIntervalSince(fetched) > 30 * 60 else { return }
        loading = true
        resolvePlace { [weak self] place in
            guard let self else { return }
            guard let place else { self.loading = false; self.failed = true; return }
            self.place = place
            self.get(WeatherReport.url(latitude: place.latitude, longitude: place.longitude)) { data in
                self.loading = false
                guard let data, let report = WeatherReport.parse(data) else { self.failed = true; return }
                self.report = report
                self.failed = false
                self.fetched = Date()
            }
        }
    }

    /// The place changed in Settings: fetch again next time Home shows.
    func invalidate() { fetched = .distantPast; place = nil; report = nil }

    /// The chosen place, or a first guess from the Mac's time zone (no Location permission needed).
    private func resolvePlace(_ done: @escaping (WeatherPlace?) -> Void) {
        if let chosen = settings.weatherPlace { done(chosen); return }
        if let place, settings.weatherPlace == nil { done(place); return }
        guard let city = WeatherPlace.cityName(fromTimeZone: TimeZone.current.identifier) else { done(nil); return }
        Self.search(city) { done($0.first) }
    }

    static func search(_ query: String, done: @escaping ([WeatherPlace]) -> Void) {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 2 else { done([]); return }
        shared.get(WeatherPlace.searchURL(trimmed)) { data in done(data.map(WeatherPlace.parseSearch) ?? []) }
    }

    private func get(_ url: URL, done: @escaping (Data?) -> Void) {
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("Dokutsu (https://github.com/kav-sw19/dokutsu)", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request) { data, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            DispatchQueue.main.async { done(ok ? data : nil) }
        }.resume()
    }
}

struct WeatherRow: View {
    @Environment(\.islandStyle) private var style
    @ObservedObject var weather: WeatherMonitor
    @ObservedObject private var settings = Settings.shared

    var body: some View {
        HStack(spacing: 8) {
            if let r = weather.report {
                Image(systemName: r.symbol).symbolRenderingMode(style.isLight ? .hierarchical : .multicolor).foregroundStyle(style.text).font(.system(size: 13)).frame(width: 16)
                Text(settings.temperatureUnit.format(r.temperature)).font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(style.text)
                Text(r.condition).font(IslandType.body).foregroundStyle(style.secondary).lineLimit(1)
                Spacer(minLength: 6)
                HStack(spacing: 6) {
                    if let rain = r.rainChance, rain >= 20 {
                        // Cyan is too faint on light themes (about 2:1), so they get blue.
                        Label("\(rain)%", systemImage: "drop.fill").font(.system(size: 11).monospacedDigit())
                            .foregroundStyle(style.isLight ? Color.blue : Color.cyan).labelStyle(CompactLabel())
                    }
                    Text("H \(settings.temperatureUnit.format(r.high))")
                    Text("L \(settings.temperatureUnit.format(r.low))")
                    if let place = weather.place {
                        Text(place.name).lineLimit(1)
                    }
                }
                .font(.system(size: 11).monospacedDigit()).foregroundStyle(style.secondary)
            } else {
                Image(systemName: weather.failed ? "cloud.slash" : "cloud").font(.system(size: 13)).foregroundStyle(style.tertiary).frame(width: 16)
                Text(weather.failed ? "Weather isn't available right now" : "Getting the weather…")
                    .font(.system(size: 11)).foregroundStyle(style.secondary)
                Spacer(minLength: 0)
            }
        }
        .modifier(RowBackground())
        .help(weather.report.map { "Feels like \(settings.temperatureUnit.format($0.feelsLike)). Weather from Open-Meteo." } ?? "")
        .onAppear { weather.refreshIfStale() }
    }
}

/// Icon and text closer together than the default label.
struct CompactLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) { configuration.icon.font(.system(size: 9)); configuration.title }
    }
}
