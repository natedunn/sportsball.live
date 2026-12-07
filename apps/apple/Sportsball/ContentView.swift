import SwiftUI

struct ContentView: View {
	@EnvironmentObject private var session: AppSession

	var body: some View {
		if session.requiresUpdate {
			UpdateRequiredView(minimumBuild: session.minimumBuild ?? "")
		} else {
			TabView {
				Tab("Scores", systemImage: "sportscourt") {
					ScoresView()
				}
				Tab("Standings", systemImage: "list.number") {
					StandingsView()
				}
				Tab("Lists", systemImage: "star.square.on.square") {
					ListsPlaceholderView()
				}
				Tab("Explore", systemImage: "magnifyingglass") {
					ExploreView()
				}
				Tab("Settings", systemImage: "gearshape") {
					SettingsView()
				}
			}
			.tint(SBTheme.accent)
			.sheet(isPresented: $session.showSignInSheet) {
				SignInSheet()
			}
		}
	}
}

private struct ListsPlaceholderView: View {
	@Environment(\.colorScheme) private var colorScheme

	var body: some View {
		NavigationStack {
			ContentUnavailableView {
				Label("Lists", systemImage: "star.square.on.square")
			} description: {
				Text("Custom basketball lists shared across web and iOS are coming next.")
			}
			.frame(maxWidth: .infinity, maxHeight: .infinity)
			.background(SBTheme.background(colorScheme))
			.navigationTitle("Lists")
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .topBarTrailing) {
					LeaguePickerMenu()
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
