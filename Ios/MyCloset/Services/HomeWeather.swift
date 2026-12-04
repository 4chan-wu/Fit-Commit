import Combine
import CoreLocation
import Foundation

struct WeatherPlace: Hashable {
    let latitude: Double
    let longitude: Double
}

struct HomeWeather: Decodable {
    let temperature: Int
    let feelsLike: Int
    let rainChance: Int?
    let condition: String
    let tip: String
    let attributionUrl: URL
    let logoUrl: URL

    var conditionDisplay: (title: String, image: String) {
        switch condition {
        case "Clear", "MostlyClear": ("맑음", "weather_badge_clear")
        case "PartlyCloudy": ("구름 조금", "weather_badge_partly_cloudy")
        case "MostlyCloudy", "Cloudy": ("흐림", "weather_badge_cloudy")
        case "Foggy", "Haze": ("안개 또는 연무", "weather_badge_fog")
        case "Breezy", "Windy": ("바람", "weather_badge_wind")
        case "Drizzle", "Rain", "HeavyRain", "SunShowers": ("비", "weather_badge_rain")
        case "Thunderstorms", "ScatteredThunderstorms", "IsolatedThunderstorms", "StrongStorms":
            ("뇌우", "weather_badge_thunder")
        case "Flurries", "Snow", "HeavySnow", "Blizzard", "Sleet", "WintryMix":
            ("눈 또는 진눈깨비", "weather_badge_snow")
        default: ("현재 기온", "weather_badge_cloudy")
        }
    }

    var outfitTip: String {
        switch tip {
        case "rain": "비에 대비해 작은 우산과 잘 마르는 신발을 챙겨보세요."
        case "cold": "따뜻한 외투에 니트나 목도리를 더해보세요."
        case "cool": "가볍게 걸칠 수 있는 재킷이나 카디건을 추천해요."
        case "hot": "통기성이 좋은 얇은 옷을 골라보세요."
        default: "가벼운 상의에 필요할 때 걸칠 얇은 겉옷을 챙겨보세요."
        }
    }

    static func fetch(for place: WeatherPlace) async throws -> Self {
        guard let base = SupabaseConfiguration.projectURL, let key = SupabaseConfiguration.anonKey,
              let token = try await AuthenticationManager.shared.validAccessToken() else {
            throw URLError(.userAuthenticationRequired)
        }
        var request = URLRequest(url: base.appending(path: "functions/v1/home-weather"), timeoutInterval: 12)
        request.httpMethod = "POST"
        request.setValue(key, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode([
            "latitude": (place.latitude * 100).rounded() / 100,
            "longitude": (place.longitude * 100).rounded() / 100
        ])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(Self.self, from: data)
    }
}

final class HomeWeatherLocation: NSObject, ObservableObject, CLLocationManagerDelegate {
    enum Failure { case denied, unavailable }

    @Published private(set) var place: WeatherPlace?
    @Published private(set) var areaName: String?
    @Published private(set) var isLocating = false
    @Published private(set) var failure: Failure?
    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var lookup: Task<Void, Never>?
    private var isRequestingFix = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func locate() {
        guard !isLocating else { return }
        failure = nil
        isLocating = true
        checkAuthorization()
    }

    func cancel() {
        lookup?.cancel()
        geocoder.cancelGeocode()
        isLocating = false
        isRequestingFix = false
        manager.stopUpdatingLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if isLocating, manager.authorizationStatus != .notDetermined { checkAuthorization() }
    }

    private func checkAuthorization() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            guard !isRequestingFix else { return }
            isRequestingFix = true
            manager.requestLocation()
        default: finish(.denied)
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard isLocating else { return }
        guard let fix = locations.last, fix.horizontalAccuracy >= 0 else { finish(.unavailable); return }
        finish(nil)
        let resolved = WeatherPlace(latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude)
        areaName = nil
        place = resolved

        // The place name is for display only. The forecast request uses rounded coordinates.
        lookup?.cancel()
        geocoder.cancelGeocode()
        lookup = Task {
            guard let placemark = try? await geocoder.reverseGeocodeLocation(fix, preferredLocale: Locale(identifier: "ko_KR")).first,
                  !Task.isCancelled, place == resolved else { return }
            let candidates = [placemark.subLocality, placemark.locality, placemark.name].compactMap { $0 }
            let neighborhood = candidates.flatMap { $0.split(whereSeparator: \.isWhitespace) }
                .first { $0.count > 1 && $0.first?.isNumber == false && ["읍", "면", "동"].contains(String($0.suffix(1))) }
            if fix.horizontalAccuracy <= 1000, let neighborhood {
                areaName = String(neighborhood)
            } else {
                let fallback = [placemark.subAdministrativeArea, placemark.locality, placemark.administrativeArea]
                    .compactMap { $0 }
                    .first { !$0.isEmpty && !["읍", "면", "동"].contains(String($0.suffix(1))) }
                areaName = fallback
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if isLocating { finish(.unavailable) }
    }

    private func finish(_ error: Failure?) {
        isLocating = false
        isRequestingFix = false
        failure = error
    }
}
