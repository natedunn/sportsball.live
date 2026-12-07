import SwiftUI

struct SettingsView: View {
	@EnvironmentObject private var session: AppSession

	var body: some View {
		NavigationStack {
			List {
				Section("Account") {
					Label("Sign in with Apple & Google coming in Milestone 2", systemImage: "person.crop.circle")
						.foregroundStyle(.secondary)
				}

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

				Section("Debug") {
					LabeledContent("Backend URL", value: session.serverURL)
					LabeledContent("Connection", value: session.isConnected ? "Connected" : "Connecting…")
					LabeledContent("Version", value: "\(AppSession.marketingVersion) (\(AppSession.buildNumber))")
					LabeledContent("Minimum Build", value: session.minimumBuild ?? "None")
					LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "Unknown")
				}
				#endif
			}
			.navigationTitle("Settings")
		}
	}
}
