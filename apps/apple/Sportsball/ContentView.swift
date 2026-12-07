import SwiftUI

struct ContentView: View {
	@EnvironmentObject private var session: AppSession

	var body: some View {
		if session.requiresUpdate {
			UpdateRequiredView(minimumBuild: session.minimumBuild ?? "")
		} else {
			TabView {
				Tab("Scores", systemImage: "sportscourt") {
					PlaceholderTabView(
						title: "Scores",
						subtitle: "Live \(session.league.displayName) scoreboard and box scores (Milestone 3).",
						systemImage: "sportscourt"
					)
				}
				Tab("Standings", systemImage: "list.number") {
					PlaceholderTabView(
						title: "Standings",
						subtitle: "\(session.league.displayName) standings, playoffs, and leaders (Milestone 3).",
						systemImage: "list.number"
					)
				}
				Tab("Lists", systemImage: "star.square.on.square") {
					PlaceholderTabView(
						title: "Lists",
						subtitle: "Custom basketball lists shared across web and iOS (Milestone 4).",
						systemImage: "star.square.on.square"
					)
				}
				Tab("Explore", systemImage: "magnifyingglass") {
					PlaceholderTabView(
						title: "Explore",
						subtitle: "Search teams, players, and public lists across leagues (Milestone 4).",
						systemImage: "magnifyingglass"
					)
				}
				Tab("Settings", systemImage: "gearshape") {
					SettingsView()
				}
			}
			.sheet(isPresented: $session.showSignInSheet) {
				SignInSheet()
			}
		}
	}
}

private struct PlaceholderTabView: View {
	@EnvironmentObject private var session: AppSession
	let title: String
	let subtitle: String
	let systemImage: String

	var body: some View {
		NavigationStack {
			ContentUnavailableView {
				Label(title, systemImage: systemImage)
			} description: {
				VStack(spacing: 8) {
					Text(subtitle)
					HStack(spacing: 6) {
						Circle()
							.fill(session.isConnected ? Color.green : Color.orange)
							.frame(width: 8, height: 8)
						Text(session.isConnected ? "Connected to Convex" : "Connecting…")
							.font(.caption)
							.foregroundStyle(.secondary)
					}
				}
			}
			.navigationTitle(title)
			.toolbar {
				ToolbarItem(placement: .topBarTrailing) {
					Picker("League", selection: $session.league) {
						ForEach(League.allCases) { league in
							Text(league.displayName).tag(league)
						}
					}
					.pickerStyle(.menu)
				}
			}
		}
	}
}

private struct UpdateRequiredView: View {
	let minimumBuild: String

	var body: some View {
		ContentUnavailableView {
			Label("Update Sportsball", systemImage: "arrow.down.app")
		} description: {
			Text("This build (\(AppSession.buildNumber)) is older than the minimum supported build (\(minimumBuild)). Update from TestFlight or the App Store to continue.")
		}
	}
}
