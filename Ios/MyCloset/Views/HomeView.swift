import SwiftUI
import SwiftData

struct HomeView: View {
    var onOpenCloset: () -> Void = {}

    @State private var feedbackTrigger = 0

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("FITCOMMIT")
                        .font(.system(size: 17, weight: .bold))
                        .tracking(1.36)
                        .frame(height: 48, alignment: .leading)

                    Text("내 옷을 한곳에\n차곡차곡 모아보세요")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(.primary)
                        .padding(.top, 24)

                    Text("사진으로 옷을 등록하고 카테고리와 계절별로 빠르게 찾아볼 수 있어요.")
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                        .lineSpacing(4)
                        .padding(.top, 14)

                    heroCard
                        .padding(.top, 28)

                    Button {
                        feedbackTrigger += 1
                        onOpenCloset()
                    } label: {
                        Text("내 옷장 열기")
                    }
                    .buttonStyle(FitPrimaryButtonStyle())
                    .sensoryFeedback(.impact(weight: .light, intensity: 0.68), trigger: feedbackTrigger)
                    .padding(.top, 24)

                    Spacer(minLength: 112)
                }
                .padding(.horizontal, FitcommitDesign.horizontalPadding)
                .padding(.top, 18)
                .padding(.bottom, 28)
                .fitResponsiveContent()
            }
            .background(FitcommitDesign.canvas.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var heroCard: some View {
        VStack(spacing: 20) {
            ZStack {
                Image(systemName: "tshirt.fill")
                    .font(.system(size: 92, weight: .regular))
                    .foregroundStyle(.white.opacity(0.94))

                Image(systemName: "sparkles")
                    .font(.system(size: 27, weight: .bold))
                    .foregroundStyle(FitcommitDesign.primary)
                    .offset(x: 44, y: -44)
            }
            .frame(width: 128, height: 128)

            Text("오늘 입을 옷부터 새로 산 옷까지\n나만의 디지털 옷장에 기록하세요.")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .frame(height: 280)
        .background {
            LinearGradient(
                colors: [Color(red: 36 / 255, green: 37 / 255, blue: 42 / 255), Color(red: 17 / 255, green: 18 / 255, blue: 22 / 255)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

#Preview {
    HomeView()
        .modelContainer(for: [UserProfile.self, BodyProfile.self, ClosetItem.self], inMemory: true)
}
