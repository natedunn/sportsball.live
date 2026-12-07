import SwiftUI

struct SettingsView: View {
	@EnvironmentObject private var session: AppSession

	var body: some View {
		NavigationStack {
			List {
				Section("Account") {
					if let user = session.currentUser {
						NavigationLink {
							AccountSettingsView()
						} label: {
							HStack(spacing: 12) {
								Image(systemName: "person.crop.circle.fill")
									.font(.title2)
									.foregroundStyle(.tint)
								VStack(alignment: .leading, spacing: 2) {
									Text(user.name?.isEmpty == false ? user.name! : (user.username ?? "Account"))
										.font(.headline)
									if let username = user.username {
										Text("@\(username)")
											.font(.caption)
											.foregroundStyle(.secondary)
									} else {
										Text(user.email)
											.font(.caption)
											.foregroundStyle(.secondary)
									}
								}
							}
							.padding(.vertical, 2)
						}
					} else {
						Button {
							session.showSignInSheet = true
						} label: {
							Label("Sign in with Apple or Google", systemImage: "person.crop.circle.badge.plus")
						}
					}
				}

				Section("Appearance") {
					Picker("Theme", selection: $session.appearance) {
						ForEach(AppearancePreference.allCases) { pref in
							Text(pref.rawValue).tag(pref)
						}
					}
					.pickerStyle(.segmented)
				}

				if showDebug {
					#if DEBUG
					Section("Backend (Debug)") {
						Picker("Environment", selection: Binding(
							get: { session.backendTarget },
							set: { session.switchBackend(to: $0) }
						)) {
							ForEach(BackendTarget.allCases) { target in
								Text(target.rawValue).tag(target)
							}
						}
						.pickerStyle(.segmented)
					}
					#endif

					Section("Debug") {
						LabeledContent("Backend URL", value: session.serverURL)
						LabeledContent("Connection", value: session.isConnected ? "Connected" : "Connecting…")
						LabeledContent("Signed In", value: session.isSignedIn ? "Yes" : "No")
						if let id = session.currentUser?._id {
							LabeledContent("User ID", value: id)
						}
						LabeledContent("Version", value: "\(AppSession.marketingVersion) (\(AppSession.buildNumber))")
						LabeledContent("Minimum Build", value: session.minimumBuild ?? "None")
						LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "Unknown")
					}
				}
			}
			.navigationTitle("Settings")
		}
	}

	private var showDebug: Bool {
		#if DEBUG
		return true
		#else
		return session.isDeveloper
		#endif
	}
}
