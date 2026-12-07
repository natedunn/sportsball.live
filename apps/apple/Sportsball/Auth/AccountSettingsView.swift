import Combine
import ConvexMobile
import SwiftUI

struct SignInMethodsResponse: Decodable {
	struct AccountInfo: Decodable {
		let email: String?
		let emailVerified: Bool
		let lastSignInAt: Double
	}

	struct ProviderInfo: Decodable {
		let enabled: Bool
		let accounts: [AccountInfo]
	}

	let apple: ProviderInfo
	let google: ProviderInfo
	let total: Double
}

struct DeletionStatusResponse: Decodable {
	let confirmation: String
	let needsApple: Bool
}

struct AccountSettingsView: View {
	@EnvironmentObject private var session: AppSession
	@Environment(\.dismiss) private var dismiss

	@State private var name: String = ""
	@State private var username: String = ""
	@State private var savingProfile = false
	@State private var profileMessage: String?

	@State private var methods: SignInMethodsResponse?
	@State private var methodsSub: AnyCancellable?
	@State private var busyProvider: String?
	@State private var authError: String?

	@State private var deletionStatus: DeletionStatusResponse?
	@State private var deletionSub: AnyCancellable?
	@State private var confirmationText = ""
	@State private var deleting = false
	@State private var deleteError: String?

	var body: some View {
		List {
			Section("Profile") {
				TextField("Display Name", text: $name)
					.textContentType(.name)
				HStack {
					Text("@").foregroundStyle(.secondary)
					TextField("username", text: $username)
						.textInputAutocapitalization(.never)
						.autocorrectionDisabled()
						.onChange(of: username) { _, next in
							let cleaned = next.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "_" }
							if cleaned != next { username = cleaned }
						}
				}
				if let email = session.currentUser?.email {
					LabeledContent("Email", value: email)
						.foregroundStyle(.secondary)
				}
				Button {
					Task { await saveProfile() }
				} label: {
					if savingProfile {
						ProgressView()
					} else {
						Text("Save Profile")
					}
				}
				.disabled(savingProfile || username.count < 3)

				if let profileMessage {
					Text(profileMessage)
						.font(.caption)
						.foregroundStyle(.secondary)
				}
			}

			Section("Sign-in Methods") {
				providerRow(
					provider: .apple,
					info: methods?.apple,
					total: Int(methods?.total ?? 0)
				)
				providerRow(
					provider: .google,
					info: methods?.google,
					total: Int(methods?.total ?? 0)
				)
				if let authError {
					Text(authError)
						.font(.caption)
						.foregroundStyle(.red)
				}
			}

			Section {
				Button("Sign Out", role: .destructive) {
					Task {
						await session.signOut()
						dismiss()
					}
				}
			}

			if let deletionStatus {
				Section {
					Text("Permanently delete your Sportsball profile, saved favorites, and connected sign-in methods.")
						.font(.caption)
						.foregroundStyle(.secondary)
					TextField("Type \"\(deletionStatus.confirmation)\"", text: $confirmationText)
						.textInputAutocapitalization(.never)
						.autocorrectionDisabled()
					if let deleteError {
						Text(deleteError)
							.font(.caption)
							.foregroundStyle(.red)
					}
					Button(role: .destructive) {
						Task { await performDelete(status: deletionStatus) }
					} label: {
						if deleting {
							ProgressView()
						} else {
							Text(deletionStatus.needsApple ? "Confirm with Apple & Delete Account" : "Delete Account")
						}
					}
					.disabled(
						deleting
							|| confirmationText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
								!= deletionStatus.confirmation
					)
				} header: {
					Text("Delete Account")
				}
			}
		}
		.navigationTitle("Account")
		.onAppear {
			name = session.currentUser?.name ?? ""
			username = session.currentUser?.username ?? ""
			subscribe()
		}
		.onDisappear {
			methodsSub?.cancel()
			deletionSub?.cancel()
		}
	}

	@ViewBuilder
	private func providerRow(
		provider: ProviderToken.Provider,
		info: SignInMethodsResponse.ProviderInfo?,
		total: Int
	) -> some View {
		let connected = !(info?.accounts.isEmpty ?? true)
		let email = info?.accounts.first?.email
		HStack {
			VStack(alignment: .leading, spacing: 2) {
				Text(provider.label)
				Text(connected ? (email ?? "Connected") : "Not connected")
					.font(.caption)
					.foregroundStyle(.secondary)
			}
			Spacer()
			if connected {
				Button("Disconnect") {
					Task { await disconnect(provider) }
				}
				.buttonStyle(.bordered)
				.disabled(total <= 1 || busyProvider != nil)
			} else {
				Button("Connect") {
					Task { await connect(provider) }
				}
				.buttonStyle(.bordered)
				.disabled(busyProvider != nil)
			}
		}
	}

	private func subscribe() {
		methodsSub = session.client
			.subscribe(to: "signInMethods:mine", yielding: SignInMethodsResponse?.self)
			.receive(on: DispatchQueue.main)
			.sink(receiveCompletion: { _ in }, receiveValue: { methods = $0 })

		deletionSub = session.client
			.subscribe(to: "account:deletionStatus", yielding: DeletionStatusResponse?.self)
			.receive(on: DispatchQueue.main)
			.sink(receiveCompletion: { _ in }, receiveValue: { deletionStatus = $0 })
	}

	private func saveProfile() async {
		savingProfile = true
		profileMessage = nil
		defer { savingProfile = false }
		do {
			try await session.client.mutation(
				"auth:updateProfile",
				with: [
					"name": name.trimmingCharacters(in: .whitespacesAndNewlines),
					"username": username.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
				]
			)
			profileMessage = "Profile saved."
		} catch let err as ClientError {
			if case .ConvexError(let data) = err {
				profileMessage = (try? JSONDecoder().decode(String.self, from: Data(data.utf8))) ?? data
			} else {
				profileMessage = "Couldn't save profile."
			}
		} catch {
			profileMessage = error.localizedDescription
		}
	}

	private func connect(_ provider: ProviderToken.Provider) async {
		authError = nil
		busyProvider = provider.rawValue
		defer { busyProvider = nil }
		do {
			try await session.connect(with: provider)
		} catch ProviderSignInError.cancelled {
			// User cancelled
		} catch {
			authError = error.localizedDescription
		}
	}

	private func disconnect(_ provider: ProviderToken.Provider) async {
		authError = nil
		busyProvider = provider.rawValue
		defer { busyProvider = nil }
		do {
			try await session.client.mutation(
				"signInMethods:disconnect",
				with: ["provider": provider.rawValue]
			)
		} catch let err as ClientError {
			if case .ConvexError(let data) = err {
				authError = (try? JSONDecoder().decode(String.self, from: Data(data.utf8))) ?? data
			} else {
				authError = "Couldn't disconnect \(provider.label)."
			}
		} catch {
			authError = error.localizedDescription
		}
	}

	private func performDelete(status: DeletionStatusResponse) async {
		deleteError = nil
		deleting = true
		defer { deleting = false }
		do {
			if status.needsApple {
				let token = try await AppleSignIn.token()
				guard let code = token.authorizationCode,
					let bundleId = Bundle.main.bundleIdentifier
				else {
					deleteError = "Apple didn't provide an authorization code. Try again."
					return
				}
				try await session.client.action(
					"account:revokeAppleWithCode",
					with: ["code": code, "bundleId": bundleId]
				)
			}
			try await session.deleteAccount(confirmation: confirmationText)
			dismiss()
		} catch ProviderSignInError.cancelled {
			// User cancelled Apple sheet
		} catch let err as ClientError {
			if case .ConvexError(let data) = err {
				let msg = (try? JSONDecoder().decode(String.self, from: Data(data.utf8))) ?? data
				deleteError = msg == "SIGN_IN_AGAIN"
					? "Please sign out and sign back in, then try deleting your account again."
					: msg
			} else {
				deleteError = "Couldn't delete account. Try again."
			}
		} catch {
			deleteError = error.localizedDescription
		}
	}
}
