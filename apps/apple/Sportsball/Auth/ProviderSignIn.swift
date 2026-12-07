import AuthenticationServices
import CryptoKit
import Foundation
import GoogleSignIn
import UIKit

struct ProviderToken: Sendable {
	enum Provider: String, Sendable {
		case apple, google
		var label: String { self == .apple ? "Apple" : "Google" }
	}

	let provider: Provider
	let idToken: String
	let nonce: String
	let name: String?
	let authorizationCode: String?
}

enum ProviderSignInError: LocalizedError {
	case cancelled
	case failed(String)

	var errorDescription: String? {
		switch self {
		case .cancelled: nil
		case .failed(let why): why
		}
	}
}

enum Nonce {
	static func make() -> String {
		var bytes = [UInt8](repeating: 0, count: 32)
		_ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
		return Data(bytes).base64EncodedString()
			.replacingOccurrences(of: "+", with: "-")
			.replacingOccurrences(of: "/", with: "_")
			.replacingOccurrences(of: "=", with: "")
	}

	static func sha256(_ value: String) -> String {
		SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
	}
}

@MainActor
enum AppleSignIn {
	static func token() async throws -> ProviderToken {
		let nonce = Nonce.make()
		let request = ASAuthorizationAppleIDProvider().createRequest()
		request.requestedScopes = [.fullName, .email]
		request.nonce = Nonce.sha256(nonce)
		let credential = try await AppleAuthorization.perform(request)
		guard let data = credential.identityToken,
			let idToken = String(data: data, encoding: .utf8)
		else {
			throw ProviderSignInError.failed("Apple didn't send a sign-in token. Try again.")
		}
		let name = credential.fullName.flatMap {
			PersonNameComponentsFormatter.localizedString(from: $0, style: .default)
		}
		return ProviderToken(
			provider: .apple,
			idToken: idToken,
			nonce: nonce,
			name: name?.isEmpty == false ? name : nil,
			authorizationCode: credential.authorizationCode.flatMap {
				String(data: $0, encoding: .utf8)
			}
		)
	}
}

@MainActor
private final class AppleAuthorization: NSObject, ASAuthorizationControllerDelegate,
	ASAuthorizationControllerPresentationContextProviding
{
	private var continuation: CheckedContinuation<ASAuthorizationAppleIDCredential, Error>?
	private var retained: AppleAuthorization?

	static func perform(_ request: ASAuthorizationAppleIDRequest) async throws
		-> ASAuthorizationAppleIDCredential
	{
		let delegate = AppleAuthorization()
		return try await withCheckedThrowingContinuation { continuation in
			delegate.continuation = continuation
			delegate.retained = delegate
			let controller = ASAuthorizationController(authorizationRequests: [request])
			controller.delegate = delegate
			controller.presentationContextProvider = delegate
			controller.performRequests()
		}
	}

	func authorizationController(
		controller: ASAuthorizationController,
		didCompleteWithAuthorization authorization: ASAuthorization
	) {
		if let credential = authorization.credential as? ASAuthorizationAppleIDCredential {
			finish(.success(credential))
		} else {
			finish(.failure(ProviderSignInError.failed("Apple didn't sign you in. Try again.")))
		}
	}

	func authorizationController(
		controller: ASAuthorizationController,
		didCompleteWithError error: Error
	) {
		if (error as? ASAuthorizationError)?.code == .canceled {
			finish(.failure(ProviderSignInError.cancelled))
		} else {
			finish(.failure(ProviderSignInError.failed("Apple didn't sign you in. Try again.")))
		}
	}

	func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
		PresentationAnchor.current
	}

	private func finish(_ result: Result<ASAuthorizationAppleIDCredential, Error>) {
		continuation?.resume(with: result)
		continuation = nil
		retained = nil
	}
}

@MainActor
enum GoogleAccount {
	static var isConfigured: Bool {
		let id = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String ?? ""
		return id.hasSuffix(".apps.googleusercontent.com")
	}

	static func token() async throws -> ProviderToken {
		guard let presenter = PresentationAnchor.topViewController else {
			throw ProviderSignInError.failed("Couldn't open Google sign-in. Try again.")
		}
		let nonce = Nonce.make()
		do {
			let result = try await GIDSignIn.sharedInstance.signIn(
				withPresenting: presenter,
				hint: nil,
				additionalScopes: nil,
				nonce: Nonce.sha256(nonce)
			)
			defer { GIDSignIn.sharedInstance.signOut() }
			guard let idToken = result.user.idToken?.tokenString else {
				throw ProviderSignInError.failed("Google didn't send a sign-in token. Try again.")
			}
			return ProviderToken(
				provider: .google,
				idToken: idToken,
				nonce: nonce,
				name: nil,
				authorizationCode: nil
			)
		} catch let error as GIDSignInError where error.code == .canceled {
			throw ProviderSignInError.cancelled
		} catch let error as ProviderSignInError {
			throw error
		} catch {
			throw ProviderSignInError.failed("Google didn't sign you in. Try again.")
		}
	}

	static func handle(_ url: URL) -> Bool {
		GIDSignIn.sharedInstance.handle(url)
	}
}

@MainActor
enum PresentationAnchor {
	static var current: ASPresentationAnchor {
		let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
		return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
	}

	static var topViewController: UIViewController? {
		var top = current.rootViewController
		while let presented = top?.presentedViewController { top = presented }
		return top
	}
}
