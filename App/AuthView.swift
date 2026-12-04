import SwiftUI

struct AuthView: View {
    @EnvironmentObject var account: AccountService
    @EnvironmentObject var store: AppStore

    enum Mode: String, CaseIterable {
        case signIn = "Sign In"
        case createAccount = "Create Account"
    }

    @State private var mode: Mode = .signIn
    @State private var displayName = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var showingResetSheet = false
    @State private var showingSetupSheet = false
    @State private var localError: String?
    @State private var showResendVerification = false

    var body: some View {
        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()
            AtmosphericHeaderBackdrop(height: 250, tintOpacity: 0.24)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    VStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(Theme.mintTint)
                                .frame(width: 68, height: 68)
                                .overlay(Circle().strokeBorder(Theme.mint.opacity(0.55), lineWidth: 1.5))
                            Image(systemName: "figure.run")
                                .font(.system(size: 28, weight: .semibold))
                                .foregroundStyle(Theme.mint)
                        }

                        Text("Personal Fitness")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(Theme.textPrimary)

                        Text(mode == .signIn
                             ? "Sign in to access your private training journal."
                             : "Create your account to build a personalized training plan.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 20)
                    }
                    .padding(.top, 52)

                    SegmentedGlassControl(selection: $mode) { $0.rawValue }
                        .padding(.horizontal, 20)

                    if !account.isConfigured {
                        supabaseSetupBanner
                            .padding(.horizontal, 20)
                    }

                    VStack(spacing: 14) {
                        if mode == .createAccount {
                            authField(icon: "person", placeholder: "Name", text: $displayName, isSecure: false, contentType: .name)
                        }

                        authField(icon: "envelope", placeholder: "Email address", text: $email, isSecure: false, contentType: .emailAddress)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.emailAddress)
                            .autocorrectionDisabled()

                        authField(icon: "lock", placeholder: "Password (8+ characters)", text: $password, isSecure: true, contentType: mode == .signIn ? .password : .newPassword)

                        if mode == .createAccount {
                            authField(icon: "lock.shield", placeholder: "Confirm password", text: $confirmPassword, isSecure: true, contentType: .newPassword)
                        }
                    }
                    .padding(.horizontal, 20)

                    if let message = localError ?? account.errorMessage {
                        Text(message)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.danger)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }

                    if let status = account.statusMessage {
                        Text(status)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.mint)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                    }

                    VStack(spacing: 12) {
                        Button {
                            Task { await submit() }
                        } label: {
                            HStack(spacing: 8) {
                                if account.isBusy {
                                    ProgressView().tint(.black)
                                }
                                Text(mode == .signIn ? "Sign In" : "Create Account")
                                    .font(.headline.weight(.bold))
                            }
                            .foregroundStyle(Color.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Capsule().fill(account.isConfigured ? Theme.mint : Theme.mint.opacity(0.35)))
                        }
                        .buttonStyle(.plain)
                        .disabled(account.isBusy || !account.isConfigured)

                        HStack(spacing: 18) {
                            if mode == .signIn {
                                Button("Forgot password?") {
                                    showingResetSheet = true
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.textSecondary)
                            }

                            if showResendVerification {
                                Button("Resend verification") {
                                    Task {
                                        do {
                                            try await account.resendVerification(email: email)
                                        } catch {
                                            localError = error.localizedDescription
                                        }
                                    }
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.mint)
                            }

                            Button(account.isConfigured ? "Auth server" : "Connect free Supabase") {
                                showingSetupSheet = true
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.mint)
                        }
                    }
                    .padding(.horizontal, 20)

                    Text("Powered by Supabase Auth free tier. Sessions are encrypted in iOS Keychain and stay usable offline once signed in.")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                        .padding(.bottom, 30)
                }
            }
        }
        .sheet(isPresented: $showingSetupSheet) {
            SupabaseConfigSheet()
                .environmentObject(account)
                .preferredColorScheme(.dark)
                .tint(Theme.mint)
        }
        .sheet(isPresented: $showingResetSheet) {
            PasswordResetSheet(initialEmail: email)
                .environmentObject(account)
                .preferredColorScheme(.dark)
                .tint(Theme.mint)
        }
    }

    private var supabaseSetupBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.shield.fill")
                    .foregroundStyle(Theme.mint)
                Text("Real Free Account Verification")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
            }
            Text("Connect your free Supabase project (50,000 free monthly users) to enable real email verification, password reset, and account sign-in.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            Button {
                showingSetupSheet = true
            } label: {
                Text("Connect Free Supabase Project")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Theme.mint))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glassCard(cornerRadius: 18, highlighted: true)
    }

    private func authField(
        icon: String,
        placeholder: String,
        text: Binding<String>,
        isSecure: Bool,
        contentType: UITextContentType
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(Theme.mint)
                .frame(width: 20)
            if isSecure {
                SecureField(placeholder, text: text)
                    .textContentType(contentType)
                    .foregroundStyle(Theme.textPrimary)
            } else {
                TextField(placeholder, text: text)
                    .textContentType(contentType)
                    .foregroundStyle(Theme.textPrimary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .glassCard(cornerRadius: 16)
    }

    private func submit() async {
        localError = nil
        showResendVerification = false
        do {
            if mode == .createAccount {
                guard password == confirmPassword else {
                    localError = "Passwords do not match."
                    return
                }
                let signedInImmediately = try await account.signUp(
                    email: email,
                    password: password,
                    displayName: displayName
                )
                if signedInImmediately, let uid = account.currentUserID {
                    store.open(accountID: uid)
                    if !displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        store.update { $0.preferences.displayName = displayName.trimmingCharacters(in: .whitespacesAndNewlines) }
                    }
                } else {
                    showResendVerification = true
                    mode = .signIn
                }
            } else {
                try await account.signIn(email: email, password: password)
                if let uid = account.currentUserID {
                    store.open(accountID: uid)
                }
            }
        } catch let err as AuthError {
            localError = err.localizedDescription
            if case .emailNotConfirmed = err {
                showResendVerification = true
            }
        } catch {
            localError = error.localizedDescription
        }
    }
}

struct SupabaseConfigSheet: View {
    @EnvironmentObject var account: AccountService
    @Environment(\.dismiss) private var dismiss
    @State private var urlText = ""
    @State private var anonKey = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    Text("1. Create a free project at supabase.com.\n2. Open Project Settings → API.\n3. Paste your Project URL and Publishable (anon) Key below.")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("PROJECT URL")
                            .font(.caption2.weight(.bold))
                            .tracking(0.8)
                            .foregroundStyle(Theme.textSecondary)
                        TextField("https://your-project.supabase.co", text: $urlText)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .padding(14)
                            .glassCard(cornerRadius: 14)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("PUBLISHABLE ANON KEY")
                            .font(.caption2.weight(.bold))
                            .tracking(0.8)
                            .foregroundStyle(Theme.textSecondary)
                        SecureField("eyJhbGciOi...", text: $anonKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(14)
                            .glassCard(cornerRadius: 14)
                    }

                    if let error {
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(Theme.danger)
                    }

                    Button {
                        do {
                            try account.saveBackendConfig(projectURL: urlText, anonKey: anonKey)
                            dismiss()
                        } catch {
                            self.error = error.localizedDescription
                        }
                    } label: {
                        Text("Save Connection")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(Color.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Capsule().fill(Theme.mint))
                    }
                    .buttonStyle(.plain)
                }
                .padding(20)
            }
            .darkScreenBackground()
            .navigationTitle("Supabase Auth")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear {
                urlText = account.config.projectURL
                anonKey = account.config.anonKey
            }
        }
    }
}

struct PasswordResetSheet: View {
    @EnvironmentObject var account: AccountService
    @Environment(\.dismiss) private var dismiss
    let initialEmail: String
    @State private var email = ""
    @State private var feedback: String?
    @State private var isError = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Text("Enter your account email and we'll send a password reset link.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)

                TextField("Email address", text: $email)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.emailAddress)
                    .autocorrectionDisabled()
                    .padding(14)
                    .glassCard(cornerRadius: 14)

                if let feedback {
                    Text(feedback)
                        .font(.caption)
                        .foregroundStyle(isError ? Theme.danger : Theme.mint)
                }

                Button {
                    Task {
                        do {
                            try await account.sendPasswordReset(email: email)
                            isError = false
                            feedback = account.statusMessage
                        } catch {
                            isError = true
                            feedback = error.localizedDescription
                        }
                    }
                } label: {
                    Text("Send Reset Link")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(Color.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(Theme.mint))
                }
                .buttonStyle(.plain)
                .disabled(account.isBusy)

                Spacer()
            }
            .padding(20)
            .darkScreenBackground()
            .navigationTitle("Reset Password")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear { email = initialEmail }
        }
    }
}

/// One-time controlled fresh-start reset modal shown when upgrading from an existing pre-V3 test install.
struct FreshStartResetSheet: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var account: AccountService
    let onComplete: () -> Void

    @State private var backupURL: URL?
    @State private var confirmReset = false

    var body: some View {
        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()
            AtmosphericHeaderBackdrop(height: 220, tintOpacity: 0.20)

            VStack(spacing: 22) {
                Spacer(minLength: 36)

                ZStack {
                    Circle()
                        .fill(Theme.mintTint)
                        .frame(width: 64, height: 64)
                    Image(systemName: "arrow.counterclockwise.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(Theme.mint)
                }

                VStack(spacing: 8) {
                    Text("Ready for a Fresh Start?")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("This one-time reset clears old test workouts, plans, nutrition logs, and streaks so you can begin cleanly with your new account and onboarding. Apple Health data is never touched.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 18)
                }

                VStack(spacing: 12) {
                    if let backupURL {
                        ShareLink(item: backupURL) {
                            HStack {
                                Image(systemName: "square.and.arrow.up")
                                Text("Share Exported Backup")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundStyle(Theme.mint)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .glassCard(cornerRadius: 16, highlighted: true)
                        }
                    } else {
                        Button {
                            backupURL = store.exportBackupFile()
                        } label: {
                            HStack {
                                Image(systemName: "externaldrive.badge.plus")
                                Text("Export Backup First (Optional)")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .foregroundStyle(Theme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .glassCard(cornerRadius: 16)
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        confirmReset = true
                    } label: {
                        Text("Start Fresh")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(Color.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(Capsule().fill(Theme.mint))
                    }
                    .buttonStyle(.plain)

                    Button {
                        FreshStartManager.markCompleted()
                        onComplete()
                    } label: {
                        Text("Keep Existing Data")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.textSecondary)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 22)

                Spacer()
            }
        }
        .alert("Confirm Fresh Start?", isPresented: $confirmReset) {
            Button("Reset App Data", role: .destructive) {
                store.performControlledFreshStart()
                FreshStartManager.markCompleted()
                Task { await account.signOut() }
                onComplete()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears your local test profile, plans, workout logs, and food logs on this iPhone. Apple Health records remain untouched. This will not run again on future updates.")
        }
    }
}
