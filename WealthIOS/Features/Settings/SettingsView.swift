import PopupView
import SwiftUI

struct SettingsView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(NetworkMonitor.self) private var network
    @Environment(AppearanceStore.self) private var appearance
    @FocusState private var serverURLFocused: Bool

    @State private var serverURL = APIClient.defaultBaseURL
    @State private var serverError: String?
    @State private var showSavedToast = false
    @State private var showSignOutConfirmation = false
    @State private var isSigningOut = false

    var body: some View {
        @Bindable var appearance = appearance

        NavigationStack {
            Form {
                if let user = auth.user {
                    Section("Account") {
                        LabeledContent("Name", value: user.name)
                            .accessibilityElement(children: .combine)
                        LabeledContent("Email", value: user.email)
                            .accessibilityElement(children: .combine)
                        LabeledContent("Role", value: user.role.capitalized)
                            .accessibilityElement(children: .combine)
                    }
                }

                Section {
                    Picker("Appearance", selection: $appearance.selection) {
                        ForEach(AppAppearance.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 0))
                    .accessibilityLabel("Appearance")
                    .accessibilityValue(appearance.selection.label)
                } header: {
                    Text("Appearance")
                } footer: {
                    Text("System follows your device's light or dark setting.")
                }

                Section("Manage") {
                    NavigationLink {
                        CategoriesView()
                    } label: {
                        Label("Categories", systemImage: "tag")
                    }
                    .accessibilityHint("Add, edit, or delete categories")
                }

                Section {
                    if let serverError {
                        ErrorBanner(message: serverError)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    }

                    connectionStatusRow

                    TextField("API server URL", text: $serverURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .submitLabel(.done)
                        .focused($serverURLFocused)
                        .accessibilityLabel("API server URL")
                        .onSubmit {
                            saveServer()
                        }

                    Button("Save server URL", action: saveServer)
                        .disabled(serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button("Reset to production") {
                        serverURL = APIClient.defaultBaseURL
                        saveServer()
                    }
                } header: {
                    Text("API server")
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
                    Button(role: .destructive) {
                        showSignOutConfirmation = true
                    } label: {
                        HStack(spacing: 10) {
                            if isSigningOut {
                                ProgressView()
                                    .accessibilityHidden(true)
                            }
                            Text("Sign out")
                        }
                    }
                    .disabled(isSigningOut)
                    .accessibilityLabel("Sign out")
                    .accessibilityValue(isSigningOut ? "In progress" : "")
                }
            }
            .navigationTitle("Settings")
            .scrollContentBackground(.hidden)
            .background(LiquidBackground())
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        serverURLFocused = false
                    }
                }
            }
            .onAppear {
                serverURL = auth.api.baseURLString
            }
            .confirmationDialog(
                "Sign out?",
                isPresented: $showSignOutConfirmation,
                titleVisibility: .visible
            ) {
                Button("Sign out", role: .destructive) {
                    Task {
                        isSigningOut = true
                        await auth.signOut()
                        isSigningOut = false
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You will need to sign in again on this device.")
            }
            .onChange(of: showSavedToast) { _, shown in
                guard shown else { return }
                AccessibilityNotification.Announcement("Server URL saved").post()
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
                    .autohideIn(1.8)
                    .closeOnTap(true)
                    .dragToDismiss(true)
                    .displayMode(.window)
                    .becomesKeyWindow(false)
            }
        }
    }

    private var isOnline: Bool {
        network.isConnected
    }

    private var connectionStatusRow: some View {
        HStack(spacing: 10) {
            Image(systemName: isOnline ? "wifi" : "wifi.slash")
                .foregroundStyle(isOnline ? Color.green : Color.orange)
                .accessibilityHidden(true)
            Text(isOnline ? "Online" : "Offline")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isOnline ? Color.primary : Color.orange)
            Spacer()
            Text(serverHost)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Connection status")
        .accessibilityValue(
            isOnline
                ? "Online, connected to \(serverHost)"
                : "Offline, connected to \(serverHost)"
        )
    }

    private var serverHost: String {
        URL(string: auth.api.baseURLString)?.host ?? auth.api.baseURLString
    }

    private func saveServer() {
        serverURLFocused = false
        guard auth.updateBaseURL(serverURL) else {
            serverError = APIClient.baseURLValidationMessage
            return
        }
        serverError = nil
        serverURL = auth.api.baseURLString
        showSavedToast = true
    }
}
