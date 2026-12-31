import ButtonKit
import GoogleSignInSwift
import PopupView
import SwiftUI

private enum AuthMode: String, CaseIterable, Identifiable {
    case signIn
    case register

    var id: String { rawValue }

    var title: String {
        switch self {
        case .signIn: return "Sign in"
        case .register: return "Create account"
        }
    }
}

private enum AuthField: Hashable {
    case name
    case household
    case email
    case password
}

private struct AuthActionError: LocalizedError {
    let message: String

    var errorDescription: String? { message }
}

struct AuthView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(NetworkMonitor.self) private var network
    @Environment(\.colorScheme) private var colorScheme

    @State private var mode: AuthMode = .signIn
    @State private var name = ""
    @State private var householdName = ""
    @State private var email = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var serverURL = APIClient.defaultBaseURL
    @State private var showServerSettings = false
    @State private var showSavedToast = false
    @FocusState private var focusedField: AuthField?
    @Namespace private var modeNamespace
    @StateObject private var googleButtonModel = GoogleSignInButtonViewModel(
        scheme: .light,
        style: .wide,
        state: .normal
    )

    var body: some View {
        ZStack {
            AuthBackground()

            ScrollView {
                VStack(spacing: 24) {
                    if !network.isConnected {
                        OfflineBanner(
                            message: "You're offline. Connect to the internet to sign in."
                        )
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    brandHeader
                    formCard
                    serverButton
                }
                .animation(.easeInOut(duration: 0.2), value: network.isConnected)
                .padding(.horizontal, 20)
                .padding(.top, 28)
                .padding(.bottom, 32)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            serverURL = auth.api.baseURLString
        }
        .onChange(of: auth.isSubmitting) { _, submitting in
            googleButtonModel.state = submitting ? .disabled : .normal
        }
        .onChange(of: auth.errorMessage) { _, message in
            guard let message else { return }
            AccessibilityNotification.Announcement(message).post()
        }
        .onChange(of: showSavedToast) { _, shown in
            guard shown else { return }
            AccessibilityNotification.Announcement("Server URL saved").post()
        }
        .sheet(isPresented: $showServerSettings) {
            ServerSettingsSheet(serverURL: $serverURL) {
                guard auth.updateBaseURL(serverURL) else { return false }
                serverURL = auth.api.baseURLString
                showSavedToast = true
                return true
            }
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
        .popup(isPresented: $showSavedToast) {
            ToastBanner(toast: .serverSaved())
        } customize: {
            $0
                .type(.floater(verticalPadding: 12, horizontalPadding: 24, useSafeAreaInset: true))
                .position(.top)
                .appearFrom(.topSlide)
                .disappearTo(.topSlide)
                .animation(.spring(response: 0.35, dampingFraction: 0.82))
                .autohideIn(2)
                .closeOnTap(true)
                .dragToDismiss(true)
                .displayMode(.window)
                .becomesKeyWindow(false)
        }
    }

    // MARK: - Header

    private var brandHeader: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.33, green: 0.34, blue: 0.95),
                                Color(red: 0.58, green: 0.27, blue: 0.93),
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 78, height: 78)
                    .shadow(color: Color.indigo.opacity(0.38), radius: 22, y: 12)
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                    .frame(width: 78, height: 78)
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.system(size: 31, weight: .bold))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)

            VStack(spacing: 4) {
                Text("WealthOS")
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                    .tracking(-0.5)
                Text("Your money, clearly.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("WealthOS. Your money, clearly.")
            .accessibilityAddTraits(.isHeader)
        }
        .padding(.top, 8)
    }

    // MARK: - Form card

    private var formCard: some View {
        VStack(spacing: 18) {
            modeSwitcher
            cardHeading
            fields
            errorBanner
            primaryButton

            HStack(spacing: 12) {
                Rectangle()
                    .fill(Color.primary.opacity(0.10))
                    .frame(height: 1)
                Text("or continue with")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                Rectangle()
                    .fill(Color.primary.opacity(0.10))
                    .frame(height: 1)
            }

            googleButton
        }
        .padding(20)
        .liquidGlass(cornerRadius: 30)
    }

    private var modeSwitcher: some View {
        HStack(spacing: 4) {
            ForEach(AuthMode.allCases) { item in
                Button {
                    selectMode(item)
                } label: {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(mode == item ? Color.white : Color.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background {
                            if mode == item {
                                Capsule(style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: [.indigo, .purple],
                                            startPoint: .leading,
                                            endPoint: .trailing
                                        )
                                    )
                                    .matchedGeometryEffect(id: "modeSelection", in: modeNamespace)
                            }
                        }
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(mode == item ? [.isSelected] : [])
            }
        }
        .padding(4)
        .background(
            Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.06),
            in: Capsule(style: .continuous)
        )
    }

    private var cardHeading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(mode == .signIn ? "Welcome back" : "Create your account")
                .font(.title2.weight(.bold))
            Text(
                mode == .signIn
                    ? "Sign in to continue to WealthOS."
                    : "A few details and you're ready to go."
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeInOut(duration: 0.2), value: mode)
    }

    @ViewBuilder
    private var fields: some View {
        VStack(spacing: 12) {
            if mode == .register {
                textField(
                    title: "Full name",
                    placeholder: "Your name",
                    text: $name,
                    systemImage: "person.fill",
                    field: .name,
                    capitalization: .words,
                    contentType: .name,
                    submitLabel: .next
                ) {
                    focusedField = .household
                }
                .transition(.opacity.combined(with: .move(edge: .top)))

                textField(
                    title: "Household name",
                    placeholder: "Optional",
                    text: $householdName,
                    systemImage: "house.fill",
                    field: .household,
                    capitalization: .words,
                    contentType: .organizationName,
                    submitLabel: .next
                ) {
                    focusedField = .email
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            textField(
                title: "Email",
                placeholder: "you@example.com",
                text: $email,
                systemImage: "envelope.fill",
                field: .email,
                capitalization: .never,
                keyboard: .emailAddress,
                contentType: .emailAddress,
                submitLabel: .next
            ) {
                focusedField = .password
            }

            passwordField

            if mode == .register {
                HStack(spacing: 6) {
                    Image(systemName: "lock.shield.fill")
                        .foregroundStyle(.indigo)
                        .accessibilityHidden(true)
                    Text("Password must be at least 8 characters.")
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)
                .transition(.opacity)
                .accessibilityElement(children: .combine)
            }
        }
        .animation(.snappy(duration: 0.28), value: mode)
    }

    @ViewBuilder
    private var errorBanner: some View {
        if let error = auth.errorMessage {
            ErrorBanner(message: error)
                .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    private var primaryButton: some View {
        AsyncButton {
            try await submit()
        } label: {
            HStack(spacing: 8) {
                Text(buttonTitle)
                Image(systemName: "arrow.right")
            }
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
        }
        .tint(.indigo)
        .liquidProminentButton()
        .asyncButtonStyle(.overlay)
        .disabledWhenLoading()
        .disabled(!canSubmit || auth.isSubmitting)
        .accessibilityLabel(buttonTitle)
        .accessibilityValue(auth.isSubmitting ? "In progress" : "")
        .accessibilityHint(auth.isSubmitting ? "Please wait" : "")
        .animation(.easeInOut(duration: 0.2), value: canSubmit)
        .animation(.easeInOut(duration: 0.2), value: auth.errorMessage)
    }

    private var googleButton: some View {
        GoogleSignInButton(viewModel: googleButtonModel, action: googleTapped)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.08), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.06), radius: 8, y: 3)
            .disabled(auth.isSubmitting)
            .accessibilityLabel("Sign in with Google")
            .accessibilityHint("Opens Google sign-in")
    }

    private var serverButton: some View {
        Button {
            focusedField = nil
            showServerSettings = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "server.rack")
                Text(serverHost)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
        }
        .liquidGlassButton()
        .accessibilityLabel("Server settings")
        .accessibilityValue(serverHost)
        .accessibilityHint("Change the API server URL")
    }

    // MARK: - Fields

    private func textField(
        title: String,
        placeholder: String,
        text: Binding<String>,
        systemImage: String,
        field: AuthField,
        capitalization: TextInputAutocapitalization = .never,
        keyboard: UIKeyboardType = .default,
        contentType: UITextContentType? = nil,
        submitLabel: SubmitLabel = .next,
        onSubmit: @escaping () -> Void = {}
    ) -> some View {
        let isFocused = focusedField == field
        return HStack(spacing: 12) {
            FieldIcon(systemName: systemImage, isFocused: isFocused)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isFocused ? Color.indigo : Color.secondary)
                    .accessibilityHidden(true)
                TextField(placeholder, text: text)
                    .font(.subheadline)
                    .textInputAutocapitalization(capitalization)
                    .autocorrectionDisabled()
                    .keyboardType(keyboard)
                    .textContentType(contentType)
                    .focused($focusedField, equals: field)
                    .submitLabel(submitLabel)
                    .onSubmit(onSubmit)
                    .accessibilityLabel(title)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .liquidGlass(
            cornerRadius: 16,
            tint: isFocused ? Color.indigo.opacity(0.22) : nil
        )
        .animation(.easeOut(duration: 0.18), value: isFocused)
        .onTapGesture {
            focusedField = field
        }
    }

    private var passwordField: some View {
        let isFocused = focusedField == .password
        return HStack(spacing: 12) {
            FieldIcon(systemName: "lock.fill", isFocused: isFocused)
            VStack(alignment: .leading, spacing: 2) {
                Text("Password")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(isFocused ? Color.indigo : Color.secondary)
                    .accessibilityHidden(true)
                Group {
                    if showPassword {
                        TextField(passwordPlaceholder, text: $password)
                            .textContentType(mode == .signIn ? .password : .newPassword)
                    } else {
                        SecureField(passwordPlaceholder, text: $password)
                            .textContentType(mode == .signIn ? .password : .newPassword)
                    }
                }
                .font(.subheadline)
                .focused($focusedField, equals: .password)
                .submitLabel(.go)
                .onSubmit {
                    if canSubmit {
                        focusedField = nil
                        Task { try? await submit() }
                    }
                }
                .accessibilityLabel("Password")
            }
            Button {
                showPassword.toggle()
            } label: {
                Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showPassword ? "Hide password" : "Show password")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .liquidGlass(
            cornerRadius: 16,
            tint: isFocused ? Color.indigo.opacity(0.22) : nil
        )
        .animation(.easeOut(duration: 0.18), value: isFocused)
        .onTapGesture {
            focusedField = .password
        }
    }

    // MARK: - Actions

    private var buttonTitle: String {
        mode == .signIn ? "Sign in" : "Create account"
    }

    private var passwordPlaceholder: String {
        mode == .signIn ? "Your password" : "Create a password"
    }

    private var canSubmit: Bool {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, !password.isEmpty else { return false }
        if mode == .register {
            let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            return !trimmedName.isEmpty && password.count >= 8
        }
        return true
    }

    private var serverHost: String {
        URL(string: auth.api.baseURLString)?.host ?? auth.api.baseURLString
    }

    private func selectMode(_ newMode: AuthMode) {
        guard mode != newMode else { return }
        focusedField = nil
        auth.errorMessage = nil
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            mode = newMode
        }
    }

    private func submit() async throws {
        focusedField = nil
        guard auth.updateBaseURL(serverURL) else {
            throw AuthActionError(message: APIClient.baseURLValidationMessage)
        }
        serverURL = auth.api.baseURLString

        switch mode {
        case .signIn:
            await auth.signIn(email: email, password: password)
        case .register:
            await auth.register(
                name: name,
                email: email,
                password: password,
                householdName: householdName
            )
        }

        if let error = auth.errorMessage {
            throw AuthActionError(message: error)
        }
    }

    private func googleTapped() {
        focusedField = nil
        auth.errorMessage = nil
        guard GoogleSignInService.isConfigured else {
            auth.errorMessage = GoogleSignInError.notConfigured.localizedDescription
            return
        }
        Task { await auth.signInWithGoogle() }
    }
}

// MARK: - Supporting views

private struct FieldIcon: View {
    let systemName: String
    let isFocused: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill((isFocused ? Color.indigo : Color.secondary).opacity(0.12))
                .frame(width: 36, height: 36)
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isFocused ? Color.indigo : Color.secondary)
        }
        .accessibilityHidden(true)
    }
}

private struct AuthBackground: View {
    var body: some View {
        LiquidBackground()
    }
}

private struct ServerSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var serverURL: String
    let onSave: () -> Bool
    @FocusState private var serverURLFocused: Bool
    @State private var validationError: String?

    var body: some View {
        NavigationStack {
            Form {
                if let validationError {
                    Section {
                        ErrorBanner(message: validationError)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    }
                }

                Section {
                    TextField(APIClient.defaultBaseURL, text: $serverURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .submitLabel(.done)
                        .focused($serverURLFocused)
                        .accessibilityLabel("API server URL")
                        .accessibilityHint("Production or local WealthOS API address")
                        .onSubmit {
                            serverURLFocused = false
                        }
                } header: {
                    Text("API server URL")
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Production: \(APIClient.defaultBaseURL)")
                        #if DEBUG
                        Text("Simulator: http://localhost:5001")
                        Text("Device: http://<your-mac-lan-ip>:5001")
                        #endif
                    }
                }

                Section {
                    Button("Reset to production") {
                        serverURL = APIClient.defaultBaseURL
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(LiquidBackground())
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Server settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        serverURLFocused = false
                        guard onSave() else {
                            validationError = APIClient.baseURLValidationMessage
                            return
                        }
                        validationError = nil
                        dismiss()
                    }
                        .fontWeight(.semibold)
                        .disabled(serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        serverURLFocused = false
                    }
                }
            }
        }
    }
}
