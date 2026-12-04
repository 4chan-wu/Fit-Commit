import ImageIO
import SwiftData
import SwiftUI

struct HomeOutfitCard: View {
    let accountID: String?
    let weather: HomeWeather?
    let refresh: Int
    let onOpenCloset: () -> Void
    let onAddClothing: () -> Void

    @Query(sort: \ClosetItem.timestamp, order: .reverse) private var localItems: [ClosetItem]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage private var savedOutfit: Data?
    @State private var remoteItems: [ClosetItem]?
    @State private var finishedLoading = false
    @State private var showingPrevious = false
    @State private var day = Date()

    init(accountID: String?, weather: HomeWeather?, refresh: Int, onOpenCloset: @escaping () -> Void,
         onAddClothing: @escaping () -> Void) {
        self.accountID = accountID
        self.weather = weather
        self.refresh = refresh
        self.onOpenCloset = onOpenCloset
        self.onAddClothing = onAddClothing
        _savedOutfit = AppStorage(AccountStorage.wornOutfitKey(userID: accountID ?? "preview"))
    }

    private var inventory: [ClosetItem] {
        guard let remoteItems else { return localItems }
        let localByRemoteID = Dictionary(localItems.compactMap { item in
            item.remoteID.map { ($0, item) }
        }, uniquingKeysWith: { first, _ in first })
        let remoteIDs = Set(remoteItems.compactMap(\.remoteID))
        let merged = remoteItems.map { remote in
            guard let id = remote.remoteID, let local = localByRemoteID[id] else { return remote }
            return local.syncStatus == "sync_failed" || !local.imageData.isEmpty ? local : remote
        } + localItems.filter { item in
            guard let id = item.remoteID, !id.isEmpty else { return true }
            return item.syncStatus == "sync_failed" && !remoteIDs.contains(id)
        }
        return merged.sorted { $0.timestamp > $1.timestamp }
    }

    var body: some View {
        let items = inventory
        let recommended = OutfitSelection.items(from: items, feelsLike: weather?.feelsLike, rain: weather?.tip == "rain")
        let record = savedOutfit.flatMap { try? JSONDecoder().decode(WornOutfit.self, from: $0) }
        let savedItems = record?.resolved(in: items) ?? []
        let wornToday = !savedItems.isEmpty && record.map { Calendar.current.isDate($0.date, inSameDayAs: day) } == true
        let canReuse = !wornToday && !savedItems.isEmpty && record?.fits(weather?.feelsLike) == true
        let usingSavedItems = wornToday || (showingPrevious && canReuse)
        let displayed = usingSavedItems ? savedItems : recommended
        let waiting = displayed.isEmpty && accountID != nil && !finishedLoading
        let unavailable = displayed.isEmpty && accountID != nil && finishedLoading && remoteItems == nil
        let isEmpty = displayed.isEmpty && !waiting && !unavailable

        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 0) {
                OutfitBannerArtwork()
                VStack(spacing: 10) {
                    Text(wornToday ? "오늘 입은 조합" : "오늘의 옷장 픽")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    if waiting {
                        ProgressView("옷장 불러오는 중").font(.subheadline)
                    } else {
                        Text(isEmpty ? "내 옷을 사진으로 추가하고 첫 코디를 골라보세요."
                             : unavailable ? "옷장을 불러오지 못했어요. 내 옷장에서 다시 확인해 주세요."
                             : usingSavedItems
                             ? (wornToday ? "오늘 입은 조합을 저장했어요." : "이전에 입었던 조합이에요.")
                             : weather?.outfitTip ?? "옷장에 최근 추가한 옷이에요.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Button(action: isEmpty ? onAddClothing : onOpenCloset) {
                        Text(isEmpty ? "첫 옷 사진 추가" : "내 옷장 보기")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 10)
                            .frame(minHeight: 44)
                            .background(FitcommitDesign.primaryDark, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 3)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
                .padding(.vertical, 19)
                .frame(maxWidth: .infinity)
            }
            .fitSurfaceCard(cornerRadius: 24)
            .clipShape(RoundedRectangle(cornerRadius: 24))

            if !displayed.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    let layout = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                        : AnyLayout(HStackLayout(alignment: .top, spacing: 9))
                    layout {
                        ForEach(displayed) { item in OutfitTile(item: item) }
                    }

                    if !wornToday, accountID != nil {
                        Button {
                            let record = WornOutfit(date: Date(), ids: displayed.map(\.outfitID), feelsLike: weather?.feelsLike)
                            if let data = try? JSONEncoder().encode(record) {
                                day = record.date
                                savedOutfit = data
                                showingPrevious = false
                            }
                        } label: {
                            Label("오늘 입었어요", systemImage: "checkmark")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(FitcommitDesign.primaryDark)
                                .padding(.horizontal, 16)
                                .frame(minHeight: 44)
                                .background(FitcommitDesign.primarySoft, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    if canReuse {
                        Button(showingPrevious ? "새로 추천한 옷 보기" : "이전에 입은 조합 다시 보기") {
                            showingPrevious.toggle()
                        }
                        .font(.footnote.weight(.semibold))
                        .frame(minHeight: 44)
                    }
                }
                .padding(16)
                .fitSurfaceCard(cornerRadius: 20)
            }
        }
        .task(id: refresh) {
            guard accountID != nil else { return }
            finishedLoading = false
            defer { if !Task.isCancelled { finishedLoading = true } }
            guard let items = try? await BackendClothesService.fetchClothes(), !Task.isCancelled else { return }
            remoteItems = items
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            day = Date()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { day = Date() }
        }
    }

}

private struct OutfitBannerArtwork: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playsEntrance = false

    var body: some View {
        HStack(spacing: 3) {
            tile("outfit_banner_jacket", colors: [
                Color(red: 50 / 255, green: 85 / 255, blue: 195 / 255),
                Color(red: 25 / 255, green: 45 / 255, blue: 118 / 255)
            ], size: 126, tilt: -6, delay: 0)
            .frame(maxWidth: .infinity)
            .layoutPriority(1)
            VStack(spacing: 3) {
                tile("outfit_banner_cap", colors: [
                    Color(red: 224 / 255, green: 227 / 255, blue: 1),
                    Color(red: 192 / 255, green: 202 / 255, blue: 1)
                ], size: 74, tilt: 9, delay: 0.15)
                tile("outfit_banner_sneaker", colors: [
                    Color(red: 168 / 255, green: 189 / 255, blue: 250 / 255),
                    Color(red: 112 / 255, green: 145 / 255, blue: 235 / 255)
                ], size: 83, tilt: -8, delay: 0.30)
            }
            .frame(width: 126)
        }
        .frame(height: 150)
        .accessibilityHidden(true)
        .onScrollVisibilityChange(threshold: 0.45) { isVisible in
            if isVisible, !reduceMotion { playsEntrance = true }
        }
    }

    private func tile(_ asset: String, colors: [Color], size: CGFloat, tilt: Double, delay: Double) -> some View {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay {
                Image(asset)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size)
                    .keyframeAnimator(initialValue: 0.0, trigger: playsEntrance) { image, movement in
                        image
                            .rotationEffect(.degrees(tilt * (1 + movement)))
                            .offset(y: -movement * 15)
                            .scaleEffect(1 + movement * 0.12)
                    } keyframes: { _ in
                        LinearKeyframe(0, duration: delay + 0.01)
                        CubicKeyframe(-0.65, duration: 0.22)
                        CubicKeyframe(0.9, duration: 0.36)
                        SpringKeyframe(0, duration: 0.70)
                    }
            }
            .clipped()
    }
}

private struct OutfitTile: View {
    let item: ClosetItem
    @State private var photo: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Color(uiColor: .secondarySystemFill)
                .frame(height: 96)
                .overlay {
                    if let photo {
                        Image(uiImage: photo)
                            .resizable()
                            .scaledToFit()
                            .padding(6)
                    } else {
                        Image(systemName: "tshirt")
                            .font(.title2)
                            .foregroundStyle(.secondary)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)

            Text(item.outfitName)
                .font(.caption.weight(.semibold))
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: item.outfitID) {
            photo = thumbnail(item.imageData)
            guard photo == nil else { return }
            for path in [item.backgroundRemovedImagePath, item.localImagePath].compactMap({ $0 }) {
                if let data = try? await BackendClothesService.loadClothingImage(path: path),
                   !Task.isCancelled, let image = thumbnail(data) {
                    photo = image
                    return
                }
            }
        }
    }

    private func thumbnail(_ data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 360
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: image)
    }
}

private struct WornOutfit: Codable {
    let date: Date
    let ids: [String]
    let feelsLike: Int?

    func resolved(in items: [ClosetItem]) -> [ClosetItem] {
        let found = ids.compactMap { id in items.first { $0.outfitID == id || $0.id.uuidString == id } }
        return found.count == ids.count ? found : []
    }

    func fits(_ temperature: Int?) -> Bool {
        guard let feelsLike, let temperature else { return true }
        return abs(feelsLike - temperature) <= 7
    }
}

private extension ClosetItem {
    var outfitID: String {
        guard let remoteID, !remoteID.isEmpty else { return id.uuidString }
        return remoteID
    }

    var outfitName: String {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard title.isEmpty || title.caseInsensitiveCompare(category) == .orderedSame else { return title }
        switch OutfitSelection.Role(category) {
        case .top: return "상의"
        case .bottom: return "하의"
        case .outer: return "겉옷"
        case .dress: return "원피스"
        case .shoes: return "신발"
        case .other: return title.isEmpty ? "옷장 아이템" : title
        }
    }
}

private enum OutfitSelection {
    enum Role {
        case top, bottom, outer, dress, shoes, other

        init(_ category: String) {
            let value = category.lowercased()
            if ["outer", "jacket", "coat", "아우터", "겉옷"].contains(where: value.contains) { self = .outer }
            else if ["top", "shirt", "상의"].contains(where: value.contains) { self = .top }
            else if ["bottom", "pants", "skirt", "하의"].contains(where: value.contains) { self = .bottom }
            else if ["dress", "원피스"].contains(where: value.contains) { self = .dress }
            else if ["shoe", "신발"].contains(where: value.contains) { self = .shoes }
            else { self = .other }
        }
    }

    static func items(from items: [ClosetItem], feelsLike: Int?, rain: Bool) -> [ClosetItem] {
        guard let feelsLike else { return Array(items.prefix(3)) }
        let seasons = feelsLike <= 5 ? ["winter", "겨울"]
            : feelsLike >= 27 ? ["summer", "여름"] : ["spring", "fall", "autumn", "봄", "가을"]
        func match(_ role: Role) -> ClosetItem? {
            let candidates = items.filter { Role($0.category) == role }
            return candidates.first { item in
                let season = item.season.lowercased()
                return season.contains("all") || season.contains("사계절") || seasons.contains(where: season.contains)
            } ?? candidates.first
        }

        let top = match(.top)
        let bottom = match(.bottom)
        let dress = match(.dress)
        var pieces = ((top == nil || bottom == nil) && dress != nil ? [dress] : [top, bottom]).compactMap { $0 }
        if feelsLike <= 17 || rain, let outer = match(.outer) { pieces.append(outer) }
        if pieces.count < 3, let shoes = match(.shoes) { pieces.append(shoes) }
        return pieces.isEmpty ? Array(items.prefix(3)) : pieces
    }
}
