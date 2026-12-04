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

    private let weatherTint = Color(red: 220 / 255, green: 230 / 255, blue: 1)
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
        VStack(alignment: .leading, spacing: 14) {
            Label(location.areaName ?? (location.place == nil ? "오늘의 날씨" : "내 위치 주변"),
                  systemImage: "location.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(weatherTint)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(.white.opacity(0.12), in: Capsule())

            if let weather = currentWeather {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center) {
                        temperature(weather)
                        Spacer(minLength: 8)
                        weatherIcon(weather)
                    }
                    VStack(spacing: 8) {
                        weatherIcon(weather)
                        temperature(weather)
                    }
                    .frame(maxWidth: .infinity)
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
                attribution(weather).frame(maxWidth: .infinity, alignment: .trailing)
            } else if let failure = location.failure {
                weatherStatus(failure == .denied
                              ? "위치를 허용하면 주변 날씨를 자동으로 보여드려요."
                              : "현재 위치를 확인할 수 없어요. 위치 서비스가 켜져 있는지 확인해 주세요.") {
                    Button(failure == .denied ? "위치 설정 열기" : "위치 다시 확인") {
                        if failure == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        } else {
                            location.locate()
                        }
                    }
                    .buttonStyle(.bordered)
                    .tint(.white)
                }
            } else if loadFailed && loadedPlace == location.place {
                weatherStatus("날씨를 불러올 수 없어요.") {
                    Button("다시 시도") { attempt += 1 }
                        .buttonStyle(.bordered)
                        .tint(.white)
                }
            } else {
                weatherStatus(location.place == nil ? "현재 위치 확인 중" : "날씨 불러오는 중", animates: true) {
                    ProgressView()
                        .tint(weatherTint)
                        .accessibilityHidden(true)
                }
            }
        }
        .foregroundStyle(.white)
        .padding([.horizontal, .top], 22)
        .padding(.bottom, currentWeather == nil ? 22 : 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            let shape = RoundedRectangle(cornerRadius: 28)
            shape.fill(LinearGradient(
                colors: [Color(red: 48 / 255, green: 75 / 255, blue: 160 / 255),
                         Color(red: 27 / 255, green: 45 / 255, blue: 108 / 255),
                         Color(red: 17 / 255, green: 28 / 255, blue: 67 / 255)],
                startPoint: .topTrailing, endPoint: .bottomLeading
            ))
            .overlay { shape.strokeBorder(.white.opacity(0.18), lineWidth: 1) }
        }
    }

    private func weatherStatus<Accessory: View>(
        _ title: String, animates: Bool = false, @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        VStack(spacing: 10) {
            WeatherArtwork(image: "weather_badge_partly_cloudy", size: 100, animates: animates)
            Text(title)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(weatherTint)
            accessory()
        }
        .frame(maxWidth: .infinity, minHeight: 140)
    }

    private func temperature(_ weather: HomeWeather) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(weather.temperature)°")
                .font(.system(size: temperatureSize, weight: .bold, design: .rounded))
                .accessibilityLabel("현재 기온 \(weather.temperature)도")
            Text(weather.conditionDisplay.title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(weatherTint)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func weatherIcon(_ weather: HomeWeather) -> some View {
        WeatherArtwork(image: weather.conditionDisplay.image, size: 150, animates: true)
    }

    private func weatherMetric(_ title: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.medium))
                .foregroundStyle(weatherTint)
            Text(value).font(.title3.weight(.semibold))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.11), in: RoundedRectangle(cornerRadius: 15))
        .accessibilityElement(children: .combine)
    }

    private func attribution(_ weather: HomeWeather) -> some View {
        Link(destination: weather.attributionUrl) {
            AsyncImage(url: weather.logoUrl) { image in
                image.resizable().scaledToFit().frame(width: 92, height: 13, alignment: .trailing)
            } placeholder: {
                Text("Apple Weather").font(.caption2).foregroundStyle(.white)
            }
            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Apple Weather 날씨 출처")
    }

    private var outfitCard: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "tshirt")
                .font(.headline)
                .foregroundStyle(FitcommitDesign.primaryDark)
                .frame(width: 42, height: 42)
                .background(FitcommitDesign.primarySoft, in: RoundedRectangle(cornerRadius: 12))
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

private struct WeatherArtwork: View {
    let image: String
    let size: CGFloat
    let animates: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playTap = false

    private struct Motion {
        var mascotOffset = 0.0
        var mascotOpacity = 1.0
        var badgeScale = 1.0
        var sparkOpacity = 0.0
    }

    var body: some View {
        Group {
            if animates && !reduceMotion {
                Self.artwork(image: image, size: size, motion: Motion())
                    .keyframeAnimator(initialValue: Motion(), trigger: playTap) { _, motion in
                        Self.artwork(image: image, size: size, motion: motion)
                    } keyframes: { _ in
                        KeyframeTrack(\.mascotOffset) {
                            MoveKeyframe(0.12)
                            CubicKeyframe(0, duration: 0.24)
                            CubicKeyframe(-0.075, duration: 0.14)
                            SpringKeyframe(0, duration: 0.30)
                        }
                        KeyframeTrack(\.mascotOpacity) {
                            MoveKeyframe(0)
                            LinearKeyframe(1, duration: 0.2)
                        }
                        KeyframeTrack(\.badgeScale) {
                            LinearKeyframe(1, duration: 0.24)
                            CubicKeyframe(0.92, duration: 0.14)
                            SpringKeyframe(1, duration: 0.30)
                        }
                        KeyframeTrack(\.sparkOpacity) {
                            LinearKeyframe(0, duration: 0.34)
                            LinearKeyframe(1, duration: 0.04)
                            LinearKeyframe(0, duration: 0.23)
                        }
                    }
                    .task(id: image) { playTap.toggle() }
            } else {
                Self.artwork(image: image, size: size, motion: Motion())
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private nonisolated static func artwork(image: String, size: CGFloat, motion: Motion) -> some View {
        ZStack(alignment: .topLeading) {
            Image(image)
                .resizable()
                .scaledToFit()
                .frame(width: size * 0.75, height: size * 0.75)
                .scaleEffect(motion.badgeScale)
                .position(x: size * 0.38, y: size * 0.41)

            Image("weather_fitcommit_mascot")
                .resizable()
                .scaledToFit()
                .frame(width: size * 0.54, height: size * 0.54)
                .position(x: size * (0.73 + motion.mascotOffset), y: size * 0.70)
                .opacity(motion.mascotOpacity)

            Image(systemName: "sparkle")
                .font(.system(size: size * 0.14, weight: .semibold))
                .foregroundStyle(Color(red: 1, green: 0.88, blue: 0.65))
                .position(x: size * 0.59, y: size * 0.59)
                .opacity(motion.sparkOpacity)
        }
        .clipped()
    }
}

#Preview {
    HomeView()
        .modelContainer(for: [UserProfile.self, BodyProfile.self, ClosetItem.self], inMemory: true)
}
