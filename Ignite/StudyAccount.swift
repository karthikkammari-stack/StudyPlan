import SwiftUI
import Combine
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import GoogleSignIn
import GoogleSignInSwift
import AuthenticationServices

/// Local saves notify the account layer only after local storage succeeds.
@MainActor enum StudyAccountSaveHook {
    static var didSave: ((AppData) -> Void)?
}

@MainActor final class StudyAccount: ObservableObject {
    static let shared = StudyAccount()
    @Published private(set) var authResolved = false
    @Published private(set) var preparingPlan = false
    @Published private(set) var email: String?
    @Published private(set) var displayName = ""
    @Published private(set) var working = false
    @Published private(set) var status = "Your plan is saved on this iPhone."
    @Published var message: String?
    @Published private(set) var needsPlanChoice = false
    @Published private(set) var hasConflict = false
    @Published private(set) var deletionRequested = false
    private var authHandle: AuthStateDidChangeListenerHandle?
    private var listener: ListenerRegistration?
    private var uploadTask: Task<Void, Never>?
    private var uid: String?
    private var generation = 0
    private var revision = 0
    private var ready = false
    private var applying = false
    private var uploading = false
    private var dirty = false
    private var inFlightPayload: String?
    private var uploadedPayload: String?
    private var guestPlan: AppData?
    private var guestCanvasAutoRefresh = false
    private var remotePlan: (AppData, Int)?
    private var connected = false
    private var deletingCloudAccount = false
    private let appleAuthorization = StudyAppleAuthorization()

    @Published private(set) var hasGoogleProvider = false
    var signedIn: Bool { uid != nil }
    var accountIdentifier: String? { uid }
    var configured: Bool { FirebaseApp.app()?.options.clientID != nil }

    static func configure() {
        guard FirebaseApp.app() == nil,
              Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist") != nil else { return }
        FirebaseApp.configure()
    }

    func start() {
        guard FirebaseApp.app() != nil else { authResolved = true; return }
        guard authHandle == nil else { return }
        StudyAccountSaveHook.didSave = { [weak self] data in self?.saved(data) }
        // Firebase restores its persisted session before this listener resolves.
        // Only the user's explicit sign-in button opens Google's account picker.
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in self?.accountChanged(user) }
        }
    }

    func signIn() async {
        guard !working, let clientID = FirebaseApp.app()?.options.clientID else {
            message = "Google sign-in is not configured yet."; return
        }
        guard StudyStore.shared.data.focus == nil else { message = "Finish your running study session before changing accounts."; return }
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }),
              var presenter = scene.windows.first(where: \.isKeyWindow)?.rootViewController else { return }
        while let presented = presenter.presentedViewController { presenter = presented }
        working = true
        defer { working = false }
        do {
            GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
            guard let token = result.user.idToken?.tokenString else { throw accountError("Google did not return an account token.") }
            let credential = GoogleAuthProvider.credential(withIDToken: token, accessToken: result.user.accessToken.tokenString)
            _ = try await Auth.auth().signIn(with: credential)
        } catch {
            if (error as NSError).domain == kGIDSignInErrorDomain && (error as NSError).code == GIDSignInError.canceled.rawValue { return }
            message = "Could not sign in. " + error.localizedDescription
        }
    }

    func signInApple() async {
        guard !working, FirebaseApp.app() != nil else { return }
        guard StudyStore.shared.data.focus == nil else { message = "Finish your running study session before changing accounts."; return }
        working = true
        defer { working = false }
        do {
            let result = try await appleAuthorization.authorize()
            let credential = OAuthProvider.appleCredential(withIDToken: result.token, rawNonce: result.nonce, fullName: result.fullName)
            _ = try await Auth.auth().signIn(with: credential)
        } catch {
            if Self.cancelled(error) { return }
            message = "Could not sign in with Apple. Apple sign-in must be enabled for the distribution team and in Firebase. " + error.localizedDescription
        }
    }

    private static func cancelled(_ error: Error) -> Bool {
        let error = error as NSError
        return (error.domain == ASAuthorizationError.errorDomain && error.code == ASAuthorizationError.canceled.rawValue)
            || (error.domain == kGIDSignInErrorDomain && error.code == GIDSignInError.canceled.rawValue)
    }

    /// Check revocation without using email to link Apple and Google identities.
    func checkAppleAuthorization() async {
        guard FirebaseApp.app() != nil, !working,
              let user = Auth.auth().currentUser,
              let provider = user.providerData.first(where: { $0.providerID == "apple.com" }) else { return }
        let originalUID = user.uid
        do {
            let state = try await ASAuthorizationAppleIDProvider().credentialState(forUserID: provider.uid)
            guard Auth.auth().currentUser?.uid == originalUID else { return }
            if state == .revoked || state == .notFound {
                try Auth.auth().signOut()
                message = "Apple sign-in access was removed. Sign in again to access your account."
            }
        } catch { /* A temporary connection failure must not sign out an offline user. */ }
    }

    private func accountChanged(_ user: FirebaseAuth.User?) {
        guard !connected || uid != user?.uid else { return }
        connected = true
        preparingPlan = user != nil
        generation += 1
        listener?.remove(); listener = nil; uploadTask?.cancel()
        ready = false; dirty = false; uploading = false; hasConflict = false; needsPlanChoice = false
        remotePlan = nil; revision = 0; uploadedPayload = nil; inFlightPayload = nil
        let store = StudyStore.shared
        let previousAccountID = store.accountID
        if previousAccountID != user?.uid {
            UserDefaults.standard.set(false, forKey: "useOnlineStudyPlanAI")
            UserDefaults.standard.set(0, forKey: "studyplan.aiConsentVersion")
            UserDefaults.standard.set(false, forKey: "assistantShareSchedule")
        }
        if store.accountID == nil && user != nil {
            guestPlan = store.data
            guestCanvasAutoRefresh = UserDefaults.standard.object(forKey: "canvasAutoRefresh") as? Bool ?? true
        }
        applying = true
        do {
            // Signed-out or invalidated credentials must not leave another
            // person's account files and service connections available locally.
            if user == nil, let previousAccountID { try store.eraseLocalAccountData(for: previousAccountID) }
            try store.switchAccount(to: user?.uid)
        }
        catch {
            applying = false
            authResolved = true; preparingPlan = false
            status = "Account data could not be opened."
            message = error.localizedDescription
            return
        }
        applying = false
        hasGoogleProvider = user?.providerData.contains { $0.providerID == "google.com" } == true
        uid = user?.uid; email = user?.email; displayName = user?.displayName ?? ""
        deletionRequested = user.map { UserDefaults.standard.bool(forKey: "accountDeletionPending." + $0.uid) } ?? false
        if let uid {
            UserDefaults.standard.set(false, forKey: "studyplan.localOnly")
            uploadedPayload = UserDefaults.standard.string(forKey: "cloudBaseline." + uid)
            revision = UserDefaults.standard.integer(forKey: "cloudRevision." + uid)
            if let uploadedPayload { dirty = (try? Self.payload(store.data)) != uploadedPayload }
        }
        authResolved = true
        guard let uid else { preparingPlan = false; status = "Your plan is saved on this iPhone."; return }
        if !displayName.isEmpty { UserDefaults.standard.set(displayName, forKey: "profileName") }
        status = "Connecting your private study plan…"
        let currentGeneration = generation
        listener = Firestore.firestore().document("users/\(uid)/state/plan").addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, error in
            Task { @MainActor in
                guard let self, currentGeneration == self.generation else { return }
                if let error { self.preparingPlan = false; self.status = "Saved on this iPhone. Cloud sync needs attention."; self.message = error.localizedDescription; return }
                guard let snapshot else { return }
                if snapshot.data()?["deleted"] as? Bool == true { self.receive(snapshot); return }
                if snapshot.metadata.isFromCache {
                    self.preparingPlan = false
                    return
                }
                guard !snapshot.metadata.hasPendingWrites else { return }
                self.receive(snapshot)
            }
        }
    }

    private func receive(_ snapshot: DocumentSnapshot) {
        guard !deletingCloudAccount else { return }
        defer { preparingPlan = false }
        if snapshot.data()?["deleted"] as? Bool == true {
            deletionRequested = true; ready = false; dirty = false
            needsPlanChoice = false; hasConflict = false; guestPlan = nil
            uploadTask?.cancel()
            if let uid {
                UserDefaults.standard.set(true, forKey: "accountDeletionPending." + uid)
                do { try StudyStore.shared.eraseLocalAccountData(for: uid) }
                catch { message = "Cloud study data was removed, but local cleanup needs another attempt. " + error.localizedDescription }
            }
            status = "Deletion requested. Finish deleting your account below."
            return
        }
        guard !deletionRequested else { return }
        do {
            guard snapshot.exists else {
                revision = 0; uploadedPayload = nil
                ready = true
                if guestPlan.map(Self.hasContent) == true && !Self.hasContent(StudyStore.shared.data) {
                    needsPlanChoice = true
                    status = "Choose which plan to start with."
                } else { dirty = true; queueUpload() }
                return
            }
            guard let fields = snapshot.data(), let payload = fields["payload"] as? String,
                  let bytes = payload.data(using: .utf8), bytes.count <= 900_000,
                  let version = fields["revision"] as? Int else { throw accountError("The saved cloud plan could not be read.") }
            let data = try JSONDecoder().decode(AppData.self, from: bytes)
            try StudyStore.validate(data)
            if payload == inFlightPayload { return }
            if payload == uploadedPayload {
                revision = max(revision, version); ready = true
                if dirty { queueUpload() }
                return
            }
            if dirty || uploading || StudyStore.shared.data.focus != nil {
                remotePlan = (data, version); hasConflict = true
                status = "Another device has changes. Review which plan to keep."
                return
            }
            try useRemote(data, revision: version)
        } catch { status = "Cloud data needs review. Your local plan is safe."; message = error.localizedDescription }
    }

    private func useRemote(_ data: AppData, revision: Int) throws {
        applying = true
        defer { applying = false }
        var next = data
        next.focus = nil; next.frozenDay = nil; next.replanNeeded = true
        try StudyStore.shared.replaceAccountPlan(next)
        self.revision = revision; uploadedPayload = try Self.payload(data)
        persistBaseline()
        ready = true; dirty = false; hasConflict = false; remotePlan = nil; needsPlanChoice = false; guestPlan = nil
        status = "Your study plan is synced."
    }

    func chooseInitialPlan(useThisIPhone: Bool) {
        guard needsPlanChoice else { return }
        do {
            if useThisIPhone, var plan = guestPlan {
                plan.focus = nil; plan.frozenDay = nil
                applying = true
                defer { applying = false }
                try StudyStore.shared.replaceAccountPlan(plan)
                if guestCanvasAutoRefresh {
                    UserDefaults.standard.set(true, forKey: "canvasAutoRefresh")
                    Task { await CanvasAutoSync.shared.refresh(force: true); CanvasAutoSync.shared.schedule() }
                }
            }
            guestPlan = nil; needsPlanChoice = false; dirty = true; queueUpload()
        } catch { message = error.localizedDescription }
    }

    func resolveConflict(useThisIPhone: Bool) {
        guard StudyStore.shared.data.focus == nil else { message = "Finish your study session before resolving changes."; return }
        guard let remotePlan else { return }
        do {
            if useThisIPhone {
                revision = remotePlan.1; self.remotePlan = nil; hasConflict = false; ready = true; dirty = true; queueUpload()
            } else { try useRemote(remotePlan.0, revision: remotePlan.1) }
        } catch { message = error.localizedDescription }
    }

    private func saved(_ data: AppData) {
        guard uid != nil, !applying, !deletingCloudAccount, !deletionRequested else { return }
        guard let payload = try? Self.payload(data), payload != uploadedPayload else { return }
        dirty = true
        if ready && !needsPlanChoice && !hasConflict { queueUpload() }
    }

    private func queueUpload() {
        uploadTask?.cancel()
        uploadTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            await self?.upload()
        }
    }

    func retrySync() {
        guard !deletingCloudAccount, !deletionRequested else { return }
        guard let uid else { return }
        if !ready || (hasConflict && remotePlan == nil) {
            let currentGeneration = generation
            Task {
                do {
                    let snapshot = try await Firestore.firestore().document("users/\(uid)/state/plan").getDocument(source: .server)
                    if currentGeneration == generation { receive(snapshot) }
                } catch { status = "Saved on this iPhone. Waiting for a cloud connection." }
            }
            return
        }
        if ready && dirty && !hasConflict && !needsPlanChoice { queueUpload() }
    }

    private func upload() async {
        guard ready, dirty, !uploading, !deletingCloudAccount, !deletionRequested, !needsPlanChoice, !hasConflict, let uid else { return }
        let uploadGeneration = generation
        do {
            let payload = try Self.payload(StudyStore.shared.data)
            if payload == uploadedPayload { dirty = false; return }
            let expected = revision
            let newRevision = expected + 1
            let document = Firestore.firestore().document("users/\(uid)/state/plan")
            let currentGeneration = generation
            uploading = true; inFlightPayload = payload; status = "Saving your private study plan…"
            defer {
                if currentGeneration == generation { uploading = false; inFlightPayload = nil }
            }
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                Firestore.firestore().runTransaction({ transaction, errorPointer -> Any? in
                    do {
                        let snapshot = try transaction.getDocument(document)
                        let current = snapshot.data()?["revision"] as? Int ?? 0
                        guard current == expected else {
                            errorPointer?.pointee = NSError(domain: "StudyPlan.SyncConflict", code: 1, userInfo: [NSLocalizedDescriptionKey: "Another device saved a newer plan."])
                            return nil
                        }
                        transaction.setData(["payload": payload, "revision": newRevision, "updatedAt": FieldValue.serverTimestamp()], forDocument: document)
                        return nil
                    } catch { errorPointer?.pointee = error as NSError; return nil }
                }, completion: { _, error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume() }
                })
            }
            guard currentGeneration == generation else { return }
            revision = max(revision, newRevision); uploadedPayload = payload
            persistBaseline()
            dirty = (try? Self.payload(StudyStore.shared.data)) != payload
            status = dirty ? "Saving recent changes…" : "Your study plan is synced."
            if dirty { queueUpload() }
        } catch {
            guard uploadGeneration == generation else { return }
            dirty = true
            status = "Saved on this iPhone. Cloud sync will retry."
            if (error as NSError).domain == "StudyPlan.SyncConflict" {
                hasConflict = true
                status = "Another device has changes. Reopen Accounts to review."
                retrySync()
            }
        }
    }

    func signOut() {
        guard StudyStore.shared.data.focus == nil else { message = "Finish your running study session first."; return }
        guard deletionRequested || (!dirty && !uploading && !hasConflict && !needsPlanChoice) else { message = "Wait for sync or resolve the plan choice before signing out. Your synced cloud plan stays in your account."; return }
        do { try Auth.auth().signOut(); GIDSignIn.sharedInstance.signOut() }
        catch { message = error.localizedDescription }
    }

    func deleteCloudAccount() async {
        guard let user = Auth.auth().currentUser, !working else { return }
        working = true; deletingCloudAccount = true
        uploadTask?.cancel()
        defer { working = false; deletingCloudAccount = false }
        do {
            let apple = user.providerData.contains { $0.providerID == "apple.com" }
            var appleCode: String?
            if apple {
                let result = try await appleAuthorization.authorize()
                guard let code = result.authorizationCode, !code.isEmpty else {
                    throw accountError("Apple did not return a code to revoke account access. Try again.")
                }
                let credential = OAuthProvider.appleCredential(withIDToken: result.token, rawNonce: result.nonce, fullName: result.fullName)
                _ = try await user.reauthenticate(with: credential)
                appleCode = code
            } else {
                guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }),
                      var presenter = scene.windows.first(where: \.isKeyWindow)?.rootViewController,
                      let clientID = FirebaseApp.app()?.options.clientID else {
                    throw accountError("Reopen Ignite and try account deletion again.")
                }
                while let presented = presenter.presentedViewController { presenter = presented }
                GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
                let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
                guard let token = result.user.idToken?.tokenString else { throw accountError("Google did not return an account token.") }
                let credential = GoogleAuthProvider.credential(withIDToken: token, accessToken: result.user.accessToken.tokenString)
                _ = try await user.reauthenticate(with: credential)
            }
            // The user confirmed and reauthenticated. Stop all new sync work,
            // including any late transaction from another signed-in device.
            generation += 1
            listener?.remove(); listener = nil; uploadTask?.cancel(); ready = false
            deletionRequested = true
            UserDefaults.standard.set(true, forKey: "accountDeletionPending." + user.uid)
            // Replace the payload with a minimal, immutable deletion marker.
            // Matching Firestore rules prevent old clients from restoring data.
            guard let projectID = FirebaseApp.app()?.options.projectID else { throw accountError("Firebase is not configured.") }
            let token = try await user.getIDToken()
            try await StudyAccountDeletion.commit(uid: user.uid, token: token, projectID: projectID)
            try StudyStore.shared.eraseLocalAccountData(for: user.uid)
            if let appleCode { try await Auth.auth().revokeToken(withAuthorizationCode: appleCode) }
            try await user.delete()
            UserDefaults.standard.removeObject(forKey: StudySchoolSource.key(accountID: user.uid))
            UserDefaults.standard.removeObject(forKey: "accountDeletionPending." + user.uid)
            GIDSignIn.sharedInstance.signOut()
            message = "Your Ignite account and its study data have been deleted."
        } catch {
            deletingCloudAccount = false
            connected = false
            accountChanged(Auth.auth().currentUser)
            if Self.cancelled(error) { return }
            message = deletionRequested
                ? "Account deletion is not finished. Connect to the internet and choose Finish account deletion. " + error.localizedDescription
                : "Could not delete your account. Nothing was deleted. " + error.localizedDescription
        }
    }

    private func persistBaseline() {
        guard let uid, let uploadedPayload else { return }
        UserDefaults.standard.set(uploadedPayload, forKey: "cloudBaseline." + uid)
        UserDefaults.standard.set(revision, forKey: "cloudRevision." + uid)
    }

    private static func hasContent(_ data: AppData) -> Bool {
        !data.classes.isEmpty || !data.events.isEmpty || !(data.checklistTasks ?? []).isEmpty || !data.records.isEmpty
    }
    private static func payload(_ data: AppData) throws -> String {
        var snapshot = data
        // Timers and generated daily blocks belong to the current device.
        snapshot.focus = nil; snapshot.frozenDay = nil; snapshot.replanNeeded = nil; snapshot.reserveNoticeDay = nil
        let encoder = JSONEncoder(); encoder.outputFormatting = .sortedKeys
        let bytes = try encoder.encode(snapshot)
        guard bytes.count <= 850_000, let text = String(data: bytes, encoding: .utf8) else { throw NSError(domain: "StudyPlan.Account", code: 2, userInfo: [NSLocalizedDescriptionKey: "Your plan is too large for cloud sync. It is still saved locally."]) }
        return text
    }
    private func accountError(_ text: String) -> NSError { NSError(domain: "StudyPlan.Account", code: 1, userInfo: [NSLocalizedDescriptionKey: text]) }
}

struct StudyAccountView: View {
    @ObservedObject private var account = StudyAccount.shared
    @State private var deleting = false
    @State private var deletingLocalPlan = false
    @ObservedObject private var store = StudyStore.shared
    @State private var conflictChoice: Bool?
    var body: some View {
        ReferenceForm {
            ReferenceFormSection("Your Ignite account") {
                if account.signedIn {
                    Label(account.displayName.isEmpty ? "Ignite account" : account.displayName, systemImage: "person.crop.circle.fill").font(.headline)
                    if let email = account.email { Text(email).font(.subheadline).foregroundStyle(.secondary) }
                    Text(account.status).font(.caption).foregroundStyle(.secondary)
                    if account.deletionRequested {
                        Text("Deletion has started. Your study plan will not sync or be restored. Finish deletion to remove your sign-in account.")
                        Button("Sign out") { account.signOut() }.disabled(account.working)
                    } else if account.needsPlanChoice {
                        Text("Bring this iPhone’s existing plan into your new account? Your original local plan stays on this iPhone.")
                        Button("Use this iPhone’s plan") { account.chooseInitialPlan(useThisIPhone: true) }
                        Button("Start with an empty account") { account.chooseInitialPlan(useThisIPhone: false) }
                    } else if account.hasConflict {
                        Text("Your account and this iPhone have different changes. Choose which complete plan to keep; plans are not combined automatically.")
                        Button("Keep this iPhone’s plan") { conflictChoice = true }
                        Button("Use the cloud plan") { conflictChoice = false }
                    } else {
                        Button("Sync now") { account.retrySync() }
                        Button("Sign out") { account.signOut() }.disabled(account.working)
                    }
                    Button(account.deletionRequested ? "Finish account deletion" : "Delete account", role: .destructive) { deleting = true }.disabled(account.working)
                } else {
                    Text("Keep calendars, deadlines, checklist tasks, study availability, and recorded progress together across your devices.")
                    StudyAppleSignInButton(account: account)
                    StudyGoogleSignInButton(account: account)

                    Button("Erase local-only plan", role: .destructive) { deletingLocalPlan = true }
                    Text("Signing in creates your private Ignite account. Google Calendar, Google Tasks, and your Canvas credentials are not synced by this connection.").font(.caption).foregroundStyle(.secondary)
                }
            }
            ReferenceFormSection("Privacy") {
                Text("Your cloud plan is private to your Firebase account. Apple or Google provides your chosen profile information and account ID. Apple lets you hide your email address. Ignite syncs your study data to Firebase after sign-in. Connection keys and Canvas feed links stay in this iPhone’s Keychain. Live timers stay on the device where they started.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .task { account.start() }
        .alert("Account", isPresented: Binding(get: { account.message != nil }, set: { if !$0 { account.message = nil } })) { Button("OK", role: .cancel) {} } message: { Text(account.message ?? "") }
        .confirmationDialog("Permanently delete your Ignite account?", isPresented: $deleting, titleVisibility: .visible) {
            Button(account.deletionRequested ? "Finish account deletion" : "Delete account", role: .destructive) { Task { await account.deleteCloudAccount() } }
        } message: { Text("This removes your sign-in account, cloud study plan, this account’s saved study data and recovery copy on this iPhone, and saved service connections. A running timer will stop. A minimal deletion marker prevents other devices from restoring the data. Other accounts and separate local-only plans are not removed. You’ll confirm your identity with Apple or Google. Once deletion starts, it cannot be undone.") }
        .confirmationDialog("Erase the local-only plan on this iPhone?", isPresented: $deletingLocalPlan, titleVisibility: .visible) {
            Button("Erase local-only plan", role: .destructive) { store.eraseLocalOnlyPlan() }
        } message: { Text("This removes the local-only calendars, tasks, study records, timer, and service connections. Saved copies for signed-in accounts are not removed.") }
        .confirmationDialog("Replace the other saved plan?", isPresented: Binding(get: { conflictChoice != nil }, set: { if !$0 { conflictChoice = nil } }), titleVisibility: .visible) {
            Button("Keep selected plan") { if let choice = conflictChoice { account.resolveConflict(useThisIPhone: choice) }; conflictChoice = nil }
            Button("Cancel", role: .cancel) { conflictChoice = nil }
        } message: { Text("This keeps the complete plan you selected. Changes found only in the other copy will not be included.") }
    }
}

/// A single full-width tap target, using Google's unmodified SDK logo.
struct StudyGoogleSignInButton: View {
    @ObservedObject var account: StudyAccount
    @ScaledMetric(relativeTo: .body) private var labelSize = 17
    private var unavailable: Bool { account.working || !account.configured }

    var body: some View {
        Button {
            Task { await account.signIn() }
        } label: {
            HStack(spacing: 12) {
                Image("GoogleSignInMark")
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
                    .accessibilityHidden(true)
                Text("Sign in with Google")
                    .font(.system(size: labelSize, weight: .medium))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Color(red: 0.12, green: 0.12, blue: 0.12))
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(.white, in: Capsule())
            .overlay(Capsule().strokeBorder(Color(red: 0.45, green: 0.47, blue: 0.46), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(StudyGoogleIdentityButtonStyle())
        .frame(maxWidth: 375)
        .padding(5)
        .background(ReferenceStyle.raised, in: Capsule())
        .overlay(Capsule().strokeBorder(ReferenceStyle.orange.opacity(0.4), lineWidth: 1))
        .frame(maxWidth: .infinity)
        .disabled(unavailable)
        .opacity(unavailable ? 0.55 : 1)
        .accessibilityLabel("Sign in with Google")
        .accessibilityHint("Sign in to sync your private study plan")
    }
}

private struct StudyGoogleIdentityButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.86 : 1)
    }
}
