import SwiftUI

struct SignInSheet: View {
	@EnvironmentObject private var session: AppSession
	@Environment(\.dismiss) private var dismiss
	@State private var busyProvider: ProviderToken.Provider?
	@State private var errorMessage: String?

	var body: some View {
		NavigationStack {
			VStack(spacing: 24) {
				Spacer()
				VStack(spacing: 12) {
					Image(systemName: "basketball.fill")
						.font(.system(size: 52))
						.foregroundStyle(.tint)
					Text("Sign in to Sportsball")
						.font(.title2.bold())
					Text("Sync your favorite teams, custom lists, and profile across iPhone, iPad, and the web.")
						.font(.subheadline)
						.foregroundStyle(.secondary)
						.multilineTextAlignment(.center)
						.padding(.horizontal)
				}

				if let errorMessage {
					Text(errorMessage)
						.font(.footnote)
						.foregroundStyle(.red)
						.multilineTextAlignment(.center)
						.padding(.horizontal)
				}

				VStack(spacing: 12) {
					Button {
						Task { await signIn(.apple) }
					} label: {
						HStack {
							if busyProvider == .apple {
								ProgressView().tint(.white)
							} else {
								Image(systemName: "apple.logo")
							}
							Text("Continue with Apple")
								.fontWeight(.semibold)
						}
						.frame(maxWidth: .infinity)
						.frame(height: 50)
					}
					.buttonStyle(.borderedProminent)
					.tint(.primary)
					.foregroundStyle(Color(uiColor: .systemBackground))
					.disabled(busyProvider != nil)

					if GoogleAccount.isConfigured {
						Button {
							Task { await signIn(.google) }
						} label: {
							HStack {
								if busyProvider == .google {
									ProgressView()
								} else {
									Image(systemName: "g.circle.fill")
								}
								Text("Continue with Google")
									.fontWeight(.semibold)
							}
							.frame(maxWidth: .infinity)
							.frame(height: 50)
						}
						.buttonStyle(.bordered)
						.disabled(busyProvider != nil)
					}
				}
				.padding(.horizontal, 24)

				Text("You can browse live scores, standings, teams, and players without an account.")
					.font(.caption)
					.foregroundStyle(.secondary)
					.multilineTextAlignment(.center)
					.padding(.horizontal, 32)
				Spacer()
			}
			.toolbar {
				ToolbarItem(placement: .cancellationAction) {
					Button("Not now") { dismiss() }
				}
			}
		}
	}

	private func signIn(_ provider: ProviderToken.Provider) async {
		errorMessage = nil
		busyProvider = provider
		defer { busyProvider = nil }
		do {
			try await session.signIn(with: provider)
			dismiss()
		} catch ProviderSignInError.cancelled {
			// User dismissed the sheet.
		} catch {
			errorMessage = error.localizedDescription
		}
	}
}
