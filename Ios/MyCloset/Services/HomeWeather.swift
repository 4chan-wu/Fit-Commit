import Combine
import CoreLocation
import Foundation

struct WeatherPlace: Identifiable, Hashable {
    let id: String
    let name: String
    let latitude: Double
    let longitude: Double

    static let cities: [Self] = [
        .init(id: "seoul", name: "서울", latitude: 37.57, longitude: 126.98),
        .init(id: "busan", name: "부산", latitude: 35.18, longitude: 129.08),
        .init(id: "incheon", name: "인천", latitude: 37.46, longitude: 126.71),
        .init(id: "daegu", name: "대구", latitude: 35.87, longitude: 128.6),
        .init(id: "daejeon", name: "대전", latitude: 36.35, longitude: 127.38),
        .init(id: "gwangju", name: "광주", latitude: 35.16, longitude: 126.85),
        .init(id: "ulsan", name: "울산", latitude: 35.54, longitude: 129.31),
        .init(id: "sejong", name: "세종", latitude: 36.48, longitude: 127.29),
        .init(id: "jeju", name: "제주", latitude: 33.5, longitude: 126.53)
    ]
}

struct HomeWeather: Decodable {
    let temperature: Int
    let feelsLike: Int
    let rainChance: Int?
    let condition: String
    let tip: String
    let attributionUrl: URL
    let logoUrl: URL

    var conditionDisplay: (title: String, icon: String) {
        switch condition {
        case "Clear", "MostlyClear": ("맑음", "sun.max")
        case "PartlyCloudy": ("구름 조금", "cloud.sun")
        case "MostlyCloudy", "Cloudy": ("흐림", "cloud")
        case "Foggy", "Haze": ("안개 또는 연무", "cloud.fog")
        case "Drizzle", "Rain", "HeavyRain", "SunShowers": ("비", "cloud.rain")
        case "Thunderstorms", "ScatteredThunderstorms", "IsolatedThunderstorms": ("뇌우", "cloud.bolt.rain")
        case "Flurries", "Snow", "HeavySnow", "Blizzard", "Sleet", "WintryMix": ("눈 또는 진눈깨비", "cloud.snow")
        default: ("현재 기온", "thermometer.medium")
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
    @Published private(set) var place: WeatherPlace?
    @Published private(set) var isLocating = false
    @Published private(set) var errorMessage: String?
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func locate() {
        errorMessage = nil
        isLocating = true
        checkAuthorization()
    }

    func cancel() {
        isLocating = false
        errorMessage = nil
        place = nil
        manager.stopUpdatingLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if isLocating, manager.authorizationStatus != .notDetermined { checkAuthorization() }
    }

    private func checkAuthorization() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        default: unavailable()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard isLocating else { return }
        guard let coordinate = locations.last?.coordinate else { unavailable(); return }
        isLocating = false
        place = .init(id: "nearby", name: "내 위치 주변", latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if isLocating { unavailable() }
    }

    private func unavailable() {
        isLocating = false
        errorMessage = "현재 위치를 확인할 수 없어요. 도시를 선택해 주세요."
    }
}
