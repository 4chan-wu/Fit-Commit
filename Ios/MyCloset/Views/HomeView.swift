import SwiftUI
import SwiftData

struct HomeView: View {
    var onOpenCloset: () -> Void = {}

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var location = HomeWeatherLocation()
    @State private var weather: HomeWeather?
    @State private var loadedPlace: WeatherPlace?
    @State private var loadFailed = false
    @State private var attempt = 0
    @ScaledMetric(relativeTo: .largeTitle) private var temperatureSize = 57.0

    private let ink = Color(red: 0.08, green: 0.16, blue: 0.28)
    private var currentWeather: HomeWeather? { loadedPlace == location.place ? weather : nil }

    private struct RequestID: Equatable {
        let place: WeatherPlace?
        let attempt: Int
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    Text("FITCOMMIT")
                        .font(.caption.weight(.black))
                        .tracking(3)
                        .foregroundStyle(FitcommitDesign.primary)

                    Text("오늘 뭐 입지?")
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)

                    weatherCard
                    outfitCard

                    Button(action: onOpenCloset) {
                        HStack {
                            Label("내 옷장 열기", systemImage: "hanger")
                            Spacer(minLength: 12)
                            Image(systemName: "arrow.up.right")
                                .accessibilityHidden(true)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FitcommitDesign.primary)
                        .padding(.horizontal, 4)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, FitcommitDesign.horizontalPadding)
                .padding(.top, 24)
                .padding(.bottom, 104)
                .fitResponsiveContent()
            }
            .background(FitcommitDesign.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { location.locate() }
            .onDisappear { location.cancel() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active, location.failure == .denied { location.locate() }
            }
            .refreshable {
                if location.place == nil { location.locate() }
                else { await loadWeather(for: location.place) }
            }
            .task(id: RequestID(place: location.place, attempt: attempt)) {
                let place = location.place
                await loadWeather(for: place)
            }
        }
    }

    private var weatherCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            Label(location.areaName ?? (location.place == nil ? "오늘의 날씨" : "내 위치 주변"),
                  systemImage: "location.fill")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.white.opacity(0.64), in: Capsule())

            if let weather = currentWeather {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center) {
                        temperature(weather)
                        Spacer(minLength: 20)
                        weatherIcon(weather)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        temperature(weather)
                        weatherIcon(weather)
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        weatherMetric("체감온도", value: "\(weather.feelsLike)°", icon: "thermometer.medium")
                        if let chance = weather.rainChance {
                            weatherMetric("강수확률 · 6시간", value: "\(chance)%", icon: "drop")
                        }
                    }
                    VStack(spacing: 8) {
                        weatherMetric("체감온도", value: "\(weather.feelsLike)°", icon: "thermometer.medium")
                        if let chance = weather.rainChance {
                            weatherMetric("강수확률 · 6시간", value: "\(chance)%", icon: "drop")
                        }
                    }
                }
                attribution(weather)
            } else if let failure = location.failure {
                Text(failure == .denied
                     ? "위치를 허용하면 주변 날씨를 자동으로 보여드려요."
                     : "현재 위치를 확인할 수 없어요. 위치 서비스가 켜져 있는지 확인해 주세요.")
                    .font(.subheadline)
                Button(failure == .denied ? "위치 설정 열기" : "위치 다시 확인") {
                    if failure == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    } else {
                        location.locate()
                    }
                }
                .buttonStyle(.bordered)
            } else if loadFailed && loadedPlace == location.place {
                Text("날씨를 불러올 수 없어요.").font(.subheadline)
                Button("다시 시도") { attempt += 1 }.buttonStyle(.bordered)
            } else {
                ProgressView(location.place == nil ? "현재 위치 확인 중" : "날씨 불러오는 중")
                    .tint(ink)
                    .frame(minHeight: 62)
            }
        }
        .foregroundStyle(ink)
        .tint(ink)
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            let shape = RoundedRectangle(cornerRadius: 28)
            shape.fill(LinearGradient(
                colors: [Color(red: 0.80, green: 0.88, blue: 0.99), Color(red: 0.94, green: 0.96, blue: 1)],
                startPoint: .topTrailing, endPoint: .bottomLeading
            ))
            .overlay(alignment: .topTrailing) {
                Circle().strokeBorder(.white.opacity(0.55), lineWidth: 1)
                    .frame(width: 235)
                    .offset(x: 73, y: -72)
                    .accessibilityHidden(true)
            }
            .clipShape(shape)
        }
    }

    private func temperature(_ weather: HomeWeather) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(weather.temperature)°")
                .font(.system(size: temperatureSize, weight: .bold, design: .rounded))
                .accessibilityLabel("현재 기온 \(weather.temperature)도")
            Text(weather.conditionDisplay.title)
                .font(.subheadline.weight(.medium))
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func weatherIcon(_ weather: HomeWeather) -> some View {
        Image(systemName: weather.conditionDisplay.icon)
            .font(.system(size: 36, weight: .medium))
            .foregroundStyle(ink)
            .frame(width: 76, height: 76)
            .background(.white.opacity(0.65), in: Circle())
            .accessibilityHidden(true)
    }

    private func weatherMetric(_ title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon).font(.caption.weight(.medium))
            Text(value).font(.title3.weight(.semibold))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 15))
        .accessibilityElement(children: .combine)
    }

    private func attribution(_ weather: HomeWeather) -> some View {
        Link(destination: weather.attributionUrl) {
            AsyncImage(url: weather.logoUrl) { image in
                image.resizable().scaledToFit().frame(maxWidth: 105, maxHeight: 14)
            } placeholder: {
                Text("Apple Weather").font(.caption2).foregroundStyle(.white)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(ink, in: Capsule())
            .frame(minHeight: 44, alignment: .leading)
        }
        .accessibilityLabel("Apple Weather 날씨 출처")
    }

    private var outfitCard: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "tshirt")
                .font(.headline)
                .foregroundStyle(ink)
                .frame(width: 42, height: 42)
                .background(Color(red: 0.98, green: 0.91, blue: 0.78), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 7) {
                Text("오늘의 옷차림").font(.headline)
                Text(currentWeather?.outfitTip ?? "날씨를 불러오면 옷차림 팁을 보여드려요.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(18)
        .fitSurfaceCard(cornerRadius: 22)
    }

    private func loadWeather(for place: WeatherPlace?) async {
        loadFailed = false
        guard let place else { return }
        do {
            let result = try await HomeWeather.fetch(for: place)
            try Task.checkCancellation()
            guard place == location.place else { return }
            weather = result
            loadedPlace = place
        } catch {
            guard !Task.isCancelled, place == location.place else { return }
            weather = nil
            loadedPlace = place
            loadFailed = true
        }
    }
}

#Preview {
    HomeView()
        .modelContainer(for: [UserProfile.self, BodyProfile.self, ClosetItem.self], inMemory: true)
}
