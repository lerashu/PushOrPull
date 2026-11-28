import SwiftUI

@MainActor final class LocalAccount: ObservableObject {
    @Published private(set) var record: DeviceCredential?
    @Published private(set) var busy = false
    @Published private(set) var storageUnavailable = false
    @Published var errorKey: String?
    @Published private(set) var guest = UserDefaults.standard.bool(forKey:"pop.local-guest.v1")
    var allowed: Bool { !storageUnavailable && (record?.signedIn == true || (record == nil && guest)) }
    init(existingProfile: Bool = false) {
        reload()
        if !UserDefaults.standard.bool(forKey:"pop.account-migrated.v1") {
            if existingProfile && record == nil && errorKey == nil { continueGuest() }
            UserDefaults.standard.set(true,forKey:"pop.account-migrated.v1")
        }
    }
    func reload() {
        do { record = try DeviceCredentialStore.read();errorKey = nil;storageUnavailable = false }
        catch { storageUnavailable = true;errorKey = "authStorageError" }
    }
    func continueGuest() { guard record == nil,!storageUnavailable else { return };guest = true;UserDefaults.standard.set(true,forKey:"pop.local-guest.v1") }
    func signUp(name: String,email: String,password: String) async {
        guard !busy,record == nil,!storageUnavailable else { return }
        busy = true;errorKey = nil;defer { busy = false }
        do {
            let value = try await Task.detached(priority:.userInitiated) { try CredentialCodec.make(name:name,email:email,password:password) }.value
            try DeviceCredentialStore.write(value,create:true);record = value;guest = false;UserDefaults.standard.removeObject(forKey:"pop.local-guest.v1")
        } catch { storageUnavailable = true;errorKey = "authStorageError" }
    }
    func signIn(email: String,password: String) async {
        guard !busy,!storageUnavailable else { return }
        errorKey = nil
        guard var value = record else { errorKey = "authNoAccount";return }
        if let until = value.blockedUntil,until > Date() { errorKey = "authTryLater";return }
        guard CredentialCodec.validPassword(password) else { errorKey = "authInvalidLogin";return }
        busy = true;defer { busy = false }
        do {
            let snapshot = value
            let matches = try await Task.detached(priority:.userInitiated) { try CredentialCodec.verify(password,record:snapshot) }.value
            if matches && CredentialCodec.email(email) == value.email {
                value.signedIn = true;value.failures = 0;value.blockedUntil = nil
                try DeviceCredentialStore.write(value,create:false);record = value
            } else {
                value.failures += 1
                if value.failures >= 5 { value.failures = 0;value.blockedUntil = Date().addingTimeInterval(60) }
                try DeviceCredentialStore.write(value,create:false);record = value;errorKey = "authInvalidLogin"
            }
        } catch { storageUnavailable = true;errorKey = "authStorageError" }
    }
    func signOut() {
        guard !busy else { return }
        do {
            if var value = record { value.signedIn = false;try DeviceCredentialStore.write(value,create:false);record = value }
            guest = false;UserDefaults.standard.removeObject(forKey:"pop.local-guest.v1");errorKey = nil
        } catch { storageUnavailable = true;errorKey = "authStorageError" }
    }
    func delete() -> Bool {
        guard !busy else { return false }
        do { try DeviceCredentialStore.delete();record = nil;guest = false;storageUnavailable = false;UserDefaults.standard.removeObject(forKey:"pop.local-guest.v1");errorKey = nil;return true }
        catch { errorKey = "authStorageError";return false }
    }
}
struct AuthView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var account: LocalAccount
    @EnvironmentObject var reminders: ReminderService
    @EnvironmentObject var health: HealthService
    @Environment(\.dismiss) private var dismiss
    @State private var registering = false
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirmation = ""
    @State private var consent = false
    @State private var forgot = false
    @State private var reset = false
    var canDismiss = false
    private var valid: Bool { CredentialCodec.validEmail(CredentialCodec.email(email)) && CredentialCodec.validPassword(password) && (!registering || (CredentialCodec.validName(name) && password == confirmation && consent)) }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:24) {
                    HStack { Brand(showsIcon:true);Spacer();LanguagePicker().labelsHidden() }
                    ZStack {
                        RoundedRectangle(cornerRadius:28).fill(LinearGradient(colors:[.orange.opacity(0.25),.orange.opacity(0.02)],startPoint:.topLeading,endPoint:.bottomTrailing))
                        VStack(alignment:.leading,spacing:14) {
                            Image(systemName:registering ? "person.badge.plus" : "person.crop.circle").font(.system(size:42,weight:.medium)).foregroundStyle(.orange).accessibilityHidden(true)
                            Text(state.t(registering ? "authJoinTitle" : "authWelcomeTitle")).font(.largeTitle.bold())
                            Text(state.t("authSubtitle")).foregroundStyle(.secondary)
                        }.frame(maxWidth:.infinity,alignment:.leading).padding(24)
                    }
                    Picker(state.t("account"),selection:$registering) { Text(state.t("login")).tag(false);Text(state.t("signup")).tag(true) }.pickerStyle(.segmented).disabled(account.record != nil || account.busy)
                    if registering {
                        field("authName",symbol:"person") { TextField(state.t("authName"),text:$name).textContentType(.name).textInputAutocapitalization(.words) }
                    }
                    field("authEmail",symbol:"envelope") { TextField(state.t("authEmail"),text:$email).textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled() }
                    field("authPassword",symbol:"lock") { SecureField(state.t("authPassword"),text:$password).textContentType(registering ? .newPassword : .password) }
                    if registering {
                        field("authConfirm",symbol:"lock.shield") { SecureField(state.t("authConfirm"),text:$confirmation).textContentType(.newPassword) }
                        Text(state.t("authPasswordRule")).font(.caption).foregroundStyle(.secondary)
                        if !confirmation.isEmpty && password != confirmation { Text(state.t("authMismatch")).font(.caption).foregroundStyle(.orange) }
                        Toggle(state.t("authConsent"),isOn:$consent)
                        HStack { NavigationLink(state.t("privacy")) { LegalView(kind:"privacy") };Spacer();NavigationLink(state.t("terms")) { LegalView(kind:"terms") } }.font(.footnote)
                    } else { Button(state.t("authForgot")) { forgot = true }.font(.footnote) }
                    if let key = account.errorKey { Text(state.t(key)).foregroundStyle(.orange).accessibilityAddTraits(.updatesFrequently) }
                    Button {
                        Task {
                            if registering { await account.signUp(name:name,email:email,password:password) }
                            else { await account.signIn(email:email,password:password) }
                            if account.allowed { password = "";confirmation = "";if canDismiss { dismiss() } }
                        }
                    } label: {
                        HStack { Spacer();if account.busy { ProgressView() } else { Text(state.t(registering ? "signup" : "login")).font(.headline);Image(systemName:"arrow.right") };Spacer() }.padding(16)
                    }.buttonStyle(.borderedProminent).disabled(!valid || account.busy || account.storageUnavailable)
                    if account.record == nil && !canDismiss { Button(state.t("guest")) { account.continueGuest() }.frame(maxWidth:.infinity).disabled(account.busy || account.storageUnavailable) }
                    Label(state.t("authLocalNote"),systemImage:"iphone").font(.footnote).foregroundStyle(.secondary)
                    if account.record != nil { Button(state.t("authReset"),role:.destructive) { reset = true }.font(.footnote).disabled(account.busy) }
                    if account.storageUnavailable { Button(state.t("authRetry")) { account.reload() } }
                }.padding(24).frame(maxWidth:560).frame(maxWidth:.infinity)
            }.background(Color(.systemBackground))
                .toolbar { if canDismiss { ToolbarItem(placement:.cancellationAction) { Button(state.t("cancel")) { dismiss() }.disabled(account.busy) } } }
                .alert(state.t("authForgot"),isPresented:$forgot) { Button(state.t("done")) { } } message: { Text(state.t("authForgotNote")) }
                .confirmationDialog(state.t("authReset"),isPresented:$reset,titleVisibility:.visible) {
                    Button(state.t("authReset"),role:.destructive) { if account.delete() { reminders.cancel();RestNotifier.shared.cancel();health.clear();state.deleteData() } }
                    Button(state.t("cancel"),role:.cancel) { }
                } message: { Text(state.t("authResetNote")) }
                .onAppear { registering = account.record == nil; if let record = account.record { email = record.email } }
                .onChange(of:registering) { _, _ in password = "";confirmation = "";account.errorKey = nil }
                .interactiveDismissDisabled(account.busy)
        }
    }
    func field<Content: View>(_ title: String,symbol: String,@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment:.leading,spacing:8) {
            Text(state.t(title)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            HStack(spacing:12) { Image(systemName:symbol).foregroundStyle(.orange).frame(width:24).accessibilityHidden(true);content().accessibilityLabel(state.t(title)) }.padding(16).background(.quaternary.opacity(0.5),in:RoundedRectangle(cornerRadius:16))
        }
    }
}
struct AccountSettingsView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var account: LocalAccount
    @State private var showAuth = false
    var body: some View {
        List {
            Section(state.t("account")) {
                if let value = account.record { HStack(alignment:.firstTextBaseline) { Text(value.name).font(.headline);Spacer(minLength:8);ActivityMemberBadge();PlusMemberBadge() };Text(value.email).textSelection(.enabled) }
                else { PlusMemberBadge() }
                Text(state.t("authLocalNote")).font(.footnote)
                if account.record == nil { Button(state.t("signup")) { showAuth = true } }
                Button(state.t("authSignOut")) { account.signOut() }.disabled(account.busy)
                Text(state.t("authDeleteNote")).font(.footnote)
            }
            Section { ActivityMilestoneSection() }
        }.navigationTitle(state.t("account"))
            .sheet(isPresented:$showAuth) { AuthView(canDismiss:true) }
    }
}

struct PlusMemberBadge: View {
    @AppStorage("pop.badge-preview") private var previewRequested = true
    @EnvironmentObject var state: AppState
    @EnvironmentObject var membership: Membership
    var body: some View {
        if membership.entitled || BadgePreviewMode.enabled(previewRequested) {
            HStack(spacing:4) {
                Image(systemName:"star.fill").font(.caption2)
                Text(verbatim:"PLUS").font(.caption2.weight(.heavy)).tracking(0.6)
            }
            .foregroundStyle(.black)
            .padding(.horizontal,9).padding(.vertical,5)
            .background(LinearGradient(colors:[.orange,Color(red:1,green:0.7,blue:0.25)],startPoint:.leading,endPoint:.trailing),in:Capsule())
            .overlay(Capsule().stroke(.orange.opacity(0.4),lineWidth:0.5))
            .fixedSize()
            .accessibilityElement(children:.ignore)
            .accessibilityLabel(state.t(membership.entitled ? "plusActive" : "badgePreviewStatus"))
        }
    }
}
