import SwiftUI
import SwiftData

struct HomeView: View {
    var onOpenCloset: () -> Void = {}

    @AppStorage("homeWeatherCity") private var cityID = ""
    @StateObject private var location = HomeWeatherLocation()
    @State private var weather: HomeWeather?
    @State private var loadedPlace: WeatherPlace?
    @State private var loadFailed = false
    @State private var attempt = 0

    private var place: WeatherPlace? {
        location.place ?? WeatherPlace.cities.first { $0.id == cityID }
    }

    private struct RequestID: Equatable {
        let place: WeatherPlace?
        let attempt: Int
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("FITCOMMIT")
                        .font(.system(size: 17, weight: .bold))
                        .tracking(1.36)
                        .frame(minHeight: 44, alignment: .leading)

                    Text("오늘 뭐 입지?")
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)

                    weatherCard

                    if let message = location.errorMessage {
                        Text(message).font(.footnote).foregroundStyle(.secondary)
                    }

                    if let weather, loadedPlace == place {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("오늘의 옷차림", systemImage: "tshirt")
                                .font(.headline)
                            Text(weather.outfitTip)
                                .foregroundStyle(.secondary)
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fitSurfaceCard()
                    }

                    Button(action: onOpenCloset) {
                        Label("내 옷장 열기", systemImage: "arrow.right")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                    }
                    .foregroundStyle(FitcommitDesign.primary)
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, FitcommitDesign.horizontalPadding)
                .padding(.top, 18)
                .padding(.bottom, 104)
                .fitResponsiveContent()
            }
            .background(FitcommitDesign.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .task(id: RequestID(place: place, attempt: attempt)) {
                await loadWeather(for: place)
            }
        }
    }

    private var weatherCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(place?.name ?? "오늘의 날씨")
                .font(.headline)

            if let weather, loadedPlace == place {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("\(weather.temperature)°")
                        .font(.system(.largeTitle, design: .rounded).weight(.bold))
                        .accessibilityLabel("현재 기온 \(weather.temperature)도")
                    Label(weather.conditionDisplay.title, systemImage: weather.conditionDisplay.icon)
                        .font(.subheadline.weight(.medium))
                }
                Text("체감 \(weather.feelsLike)°")
                    .font(.subheadline)
                if let chance = weather.rainChance {
                    Text("앞으로 6시간 최대 강수확률 \(chance)%")
                        .font(.subheadline)
                }
                Link(destination: weather.attributionUrl) {
                    AsyncImage(url: weather.logoUrl) { image in
                        image.resizable().scaledToFit().frame(maxWidth: 120, maxHeight: 18, alignment: .leading)
                    } placeholder: {
                        Text("Apple Weather").font(.caption)
                    }
                    .frame(minHeight: 32, alignment: .leading)
                }
                .accessibilityLabel("Apple Weather 날씨 출처")
            } else if loadFailed && loadedPlace == place {
                Text("날씨를 불러올 수 없어요.")
                Button("다시 시도") { attempt += 1 }
            } else if place != nil || location.isLocating {
                ProgressView(location.isLocating ? "현재 위치 확인 중" : "날씨 불러오는 중")
                    .tint(.white)
            } else {
                Text("현재 위치를 사용하거나 날씨를 볼 도시를 선택해 주세요.")
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { locationButton; cityMenu }
                VStack(alignment: .leading, spacing: 4) { locationButton; cityMenu }
            }
        }
        .foregroundStyle(.white)
        .tint(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [Color(red: 0.14, green: 0.32, blue: 0.61), Color(red: 0.07, green: 0.16, blue: 0.34)],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 22)
        )
    }

    private var locationButton: some View {
        Button {
            location.locate()
        } label: {
            Label("현재 위치 사용", systemImage: "location")
                .frame(minHeight: 44)
        }
        .disabled(location.isLocating)
    }

    private var cityMenu: some View {
        Menu {
            ForEach(WeatherPlace.cities) { city in
                Button(city.name) {
                    location.cancel()
                    cityID = city.id
                    attempt += 1
                }
            }
        } label: {
            Label("도시 선택", systemImage: "building.2")
                .frame(minHeight: 44)
        }
    }

    private func loadWeather(for place: WeatherPlace?) async {
        weather = nil
        loadedPlace = nil
        loadFailed = false
        guard let place else { return }
        do {
            let result = try await HomeWeather.fetch(for: place)
            try Task.checkCancellation()
            weather = result
            loadedPlace = place
        } catch {
            guard !Task.isCancelled else { return }
            loadedPlace = place
            loadFailed = true
        }
    }
}

#Preview {
    HomeView()
        .modelContainer(for: [UserProfile.self, BodyProfile.self, ClosetItem.self], inMemory: true)
}
