import SwiftUI

@main
struct SportsballApp: App {
	@StateObject private var session = AppSession()

	var body: some Scene {
		WindowGroup {
			ContentView()
				.environmentObject(session)
				.preferredColorScheme(session.colorScheme)
				.onOpenURL { url in
					_ = GoogleAccount.handle(url)
				}
		}
	}
}
