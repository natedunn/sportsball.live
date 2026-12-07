import SwiftUI

@main
struct SportsballApp: App {
	@StateObject private var session = AppSession()

	var body: some Scene {
		WindowGroup {
			ContentView()
				.environmentObject(session)
		}
	}
}
