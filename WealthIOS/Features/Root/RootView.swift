import SwiftUI

struct RootView: View {
    @Environment(AuthStore.self) private var auth

    var body: some View {
        Group {
            switch auth.phase {
            case .loading:
                LaunchView()
            case .signedOut:
                AuthView()
            case .signedIn:
                MainTabView()
            }
        }
        .tint(.indigo)
    }
}

private struct LaunchView: View {
    var body: some View {
        ZStack {
            LiquidBackground()

            VStack(spacing: 18) {
                ZStack {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [.indigo, .purple],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).liquidSpecularStroke())
                        .frame(width: 76, height: 76)
                        .shadow(color: .indigo.opacity(0.35), radius: 18, y: 8)
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(.white)
                }
                .accessibilityHidden(true)
                Text("WealthOS")
                    .font(.title.bold())
                ProgressView()
                    .padding(.top, 4)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("WealthOS")
        .accessibilityValue("Starting up")
        .accessibilityAddTraits(.updatesFrequently)
    }
}
