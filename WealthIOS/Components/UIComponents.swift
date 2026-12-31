import SwiftUI

struct Card<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .liquidGlass(cornerRadius: 22)
    }
}

struct SectionTitle: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.headline)
            .padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

struct ErrorBanner: View {
    let message: String
    var onRetry: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            if let onRetry {
                Button("Retry", action: onRetry)
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.plain)
                    .accessibilityLabel("Retry")
            }
        }
        .padding(12)
        .liquidGlass(cornerRadius: 16, tint: .orange.opacity(0.30))
    }
}

struct OfflineBanner: View {
    var message: String = "You're offline. Showing the last loaded data."
    var onRetry: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.slash")
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            Text(message)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            if let onRetry {
                Button("Retry", action: onRetry)
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.plain)
                    .accessibilityLabel("Retry")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .liquidGlass(cornerRadius: 16, tint: .orange.opacity(0.30))
        .accessibilityElement(children: onRetry == nil ? .combine : .contain)
    }
}

struct LoadingStateView: View {
    let title: String
    var message: String? = nil

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.regular)
                .accessibilityHidden(true)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, message].compactMap { $0 }.joined(separator: ". "))
        .accessibilityAddTraits(.updatesFrequently)
    }
}

struct StatusStateView: View {
    let systemImage: String
    let title: String
    let message: String
    var actionTitle: String? = "Try again"
    var action: (() -> Void)?
    var tint: Color = .indigo

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 32, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 72, height: 72)
                .background(tint.opacity(0.12), in: Circle())
                .overlay(Circle().liquidSpecularStroke(lineWidth: 1))
                .accessibilityHidden(true)
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(action: action) {
                    Label(actionTitle, systemImage: "arrow.clockwise")
                        .frame(maxWidth: 220)
                }
                .liquidProminentButton()
                .padding(.top, 4)
                .accessibilityLabel(actionTitle)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 20)
    }
}

struct OfflineStateView: View {
    var title: String = "You're offline"
    var message: String = "Connect to the internet and try again."
    let onRetry: () -> Void

    var body: some View {
        StatusStateView(
            systemImage: "wifi.slash",
            title: title,
            message: message,
            actionTitle: "Try again",
            action: onRetry,
            tint: .orange
        )
    }
}

struct ToastBanner: View {
    let toast: ToastMessage

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: iconName)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(toast.message)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .liquidGlass(in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(toast.message)
    }

    private var iconName: String {
        switch toast.style {
        case .success:
            return "checkmark.circle.fill"
        case .error:
            return "exclamationmark.triangle.fill"
        case .info:
            return "trash.fill"
        }
    }

    private var tint: Color {
        switch toast.style {
        case .success:
            return .green
        case .error:
            return .orange
        case .info:
            return .indigo
        }
    }
}

extension View {
    /// Wraps full-screen state views in the same rounded card surface used across the app.
    func cardStyle() -> some View {
        self
            .frame(maxWidth: .infinity)
            .liquidGlass(cornerRadius: 24)
    }
}

struct EmptyStateView: View {
    let systemImage: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(.indigo)
                .frame(width: 72, height: 72)
                .background(Color.indigo.opacity(0.12), in: Circle())
                .overlay(Circle().liquidSpecularStroke(lineWidth: 1))
                .accessibilityHidden(true)
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title). \(message)")
    }
}
