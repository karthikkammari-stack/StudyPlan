import SwiftUI
import AuthenticationServices
import CryptoKit
import Security

/// A fresh nonce is generated for every request, including deletion reauthentication.
@MainActor final class StudyAppleAuthorization: NSObject,
    ASAuthorizationControllerDelegate,
    ASAuthorizationControllerPresentationContextProviding {
    struct Result {
        let token: String
        let nonce: String
        let fullName: PersonNameComponents?
        let authorizationCode: String?
    }
    private var continuation: CheckedContinuation<Result, Error>?
    private var nonce = ""
    private var controller: ASAuthorizationController?
    private var anchor = UIWindow()

    static func freshNonce() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            throw NSError(domain: "StudyPlan.Apple", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not securely start Apple sign-in. Try again."])
        }
        return Data(bytes).base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
    static func hash(_ nonce: String) -> String {
        SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    func authorize() async throws -> Result {
        guard continuation == nil else { throw CocoaError(.userCancelled) }
        guard let window = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })?.windows.first(where: \.isKeyWindow) else {
            throw NSError(domain: "StudyPlan.Apple", code: 2, userInfo: [NSLocalizedDescriptionKey: "Reopen Ignite and try Apple sign-in again."])
        }
        anchor = window
        nonce = try Self.freshNonce()
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = Self.hash(nonce)
        let requestController = ASAuthorizationController(authorizationRequests: [request])
        requestController.delegate = self
        requestController.presentationContextProvider = self
        controller = requestController
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            requestController.performRequests()
        }
    }
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor { anchor }
    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let bytes = credential.identityToken, let token = String(data: bytes, encoding: .utf8), !nonce.isEmpty else {
            finish(.failure(NSError(domain: "StudyPlan.Apple", code: 3, userInfo: [NSLocalizedDescriptionKey: "Apple did not return a valid sign-in token."])))
            return
        }
        finish(.success(Result(token: token, nonce: nonce, fullName: credential.fullName,
            authorizationCode: credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) })))
    }
    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) { finish(.failure(error)) }
    private func finish(_ result: Swift.Result<Result, Error>) {
        let completion = continuation
        continuation = nil; controller = nil; nonce = ""
        completion?.resume(with: result)
    }
}

/// Use Apple's own identity control; the surrounding surface matches Google.
struct StudyAppleSignInButton: View {
    @ObservedObject var account: StudyAccount
    var body: some View {
        Button { Task { await account.signInApple() } } label: {
            StudyAppleIdentityControl().frame(maxWidth: 375).frame(height: 52).allowsHitTesting(false)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 375)
        .clipShape(Capsule()).padding(5)
        .background(ReferenceStyle.raised, in: Capsule())
        .overlay(Capsule().strokeBorder(ReferenceStyle.orange.opacity(0.4), lineWidth: 1))
        .frame(maxWidth: .infinity)
        .disabled(account.working || !account.configured)
        .opacity(account.working || !account.configured ? 0.55 : 1)
        .accessibilityLabel("Sign in with Apple")
    }
}
private struct StudyAppleIdentityControl: UIViewRepresentable {
    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(type: .signIn, style: .white)
        button.cornerRadius = 26
        button.isUserInteractionEnabled = false
        button.isAccessibilityElement = false
        return button
    }
    func updateUIView(_ view: ASAuthorizationAppleIDButton, context: Context) { }
}
