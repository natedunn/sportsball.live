import Combine
import ConvexMobile
import SwiftUI

enum League: String, CaseIterable, Identifiable {
	case nba
	case wnba
	case gleague

	var id: String { rawValue }

	var displayName: String {
		switch self {
		case .nba: "NBA"
		case .wnba: "WNBA"
		case .gleague: "G League"
		}
	}

	var convexPrefix: String { rawValue }
}

enum BackendTarget: String, CaseIterable, Identifiable {
	case worktree = "This worktree"
	case staging = "Staging"

	var id: String { rawValue }
}

enum AppearancePreference: String, CaseIterable, Identifiable {
	case system = "System"
	case light = "Light"
	case dark = "Dark"

	var id: String { rawValue }

	var colorScheme: ColorScheme? {
		switch self {
		case .system: nil
		case .light: .light
		case .dark: .dark
		}
	}
}

struct UserProfile: Decodable, Equatable {
	let _id: String
	let email: String
	let name: String?
	let image: String?
	let username: String?
	let displayUsername: String?
}

struct FavoriteTeam: Decodable, Identifiable, Equatable {
	let _id: String
	let league: String
	let teamId: String
	let teamSlug: String
	let addedAt: Double

	var id: String { _id }
}

private struct AppRequirements: Decodable {
	let minimumSportsballIosBuild: String?
}

@MainActor
final class AppSession: ObservableObject {
	private static let selectedBackendKey = "debugSelectedBackend"
	private static let appearanceKey = "appearancePreference"

	static let builtInServerURL: String =
		Bundle.main.object(forInfoDictionaryKey: "SportsballConvexURL") as? String ?? ""

	static let stagingServerURL: String =
		Bundle.main.object(forInfoDictionaryKey: "SportsballStagingURL") as? String ?? ""

	static let webBaseURL: String =
		Bundle.main.object(forInfoDictionaryKey: "SportsballWebURL") as? String ?? "https://sportsball.live"

	static let marketingVersion: String =
		Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"

	static let buildNumber: String =
		Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"

	@Published var league: League = .nba
	@Published var appearance: AppearancePreference {
		didSet {
			UserDefaults.standard.set(appearance.rawValue, forKey: Self.appearanceKey)
		}
	}
	@Published var showSignInSheet = false

	@Published private(set) var backendTarget: BackendTarget = .worktree
	@Published private(set) var serverURL: String
	@Published private(set) var client: ConvexClientWithAuth<AuthTokens>
	private(set) var auth: SportsballAuth

	@Published private(set) var isSignedIn = false
	@Published private(set) var currentUser: UserProfile?
	@Published private(set) var favorites: [FavoriteTeam] = []
	@Published private(set) var isDeveloper = false
	@Published private(set) var minimumBuild: String?
	@Published private(set) var isConnected = false
	@Published private(set) var currentSeasons: [League: String] = [:]

	private var cancellables: Set<AnyCancellable> = []

	func currentSeason(for league: League) -> String {
		if let loaded = currentSeasons[league], !loaded.isEmpty {
			return loaded
		}
		switch league {
		case .wnba: return "2026"
		case .nba, .gleague: return "2025-26"
		}
	}

	var colorScheme: ColorScheme? { appearance.colorScheme }

	var requiresUpdate: Bool {
		guard let minBuild = minimumBuild, !minBuild.isEmpty else { return false }
		return Self.compareBuild(Self.buildNumber, isOlderThan: minBuild)
	}

	init() {
		let savedAppearance = UserDefaults.standard.string(forKey: Self.appearanceKey)
		self.appearance = AppearancePreference(rawValue: savedAppearance ?? "") ?? .system

		#if DEBUG
		let saved = UserDefaults.standard.string(forKey: Self.selectedBackendKey)
		let initialTarget: BackendTarget =
			(saved == BackendTarget.staging.rawValue && !Self.stagingServerURL.isEmpty)
			? .staging
			: .worktree
		#else
		let initialTarget: BackendTarget = .worktree
		#endif

		let initialURL = Self.url(for: initialTarget)
		let initialAuth = SportsballAuth(deploymentUrl: initialURL)
		self.backendTarget = initialTarget
		self.serverURL = initialURL
		self.auth = initialAuth
		self.client = ConvexClientWithAuth(deploymentUrl: initialURL, authProvider: initialAuth)

		wireSubscriptions()
		restoreSavedSession()
	}

	#if DEBUG
	func switchBackend(to target: BackendTarget) {
		guard target != backendTarget else { return }
		let nextURL = Self.url(for: target)
		guard !nextURL.isEmpty else { return }
		UserDefaults.standard.set(target.rawValue, forKey: Self.selectedBackendKey)
		backendTarget = target
		serverURL = nextURL
		isConnected = false
		isSignedIn = false
		currentUser = nil
		favorites = []
		isDeveloper = false
		minimumBuild = nil

		let nextAuth = SportsballAuth(deploymentUrl: nextURL)
		auth = nextAuth
		client = ConvexClientWithAuth(deploymentUrl: nextURL, authProvider: nextAuth)

		wireSubscriptions()
		restoreSavedSession()
	}
	#endif

	func isFavorite(league: League, teamId: String) -> Bool {
		favorites.contains { $0.league == league.rawValue && $0.teamId == teamId }
	}

	func toggleFavorite(league: League, teamId: String, teamSlug: String) async {
		guard isSignedIn else {
			showSignInSheet = true
			return
		}
		do {
			try await client.mutation(
				"favorites:toggleFavorite",
				with: [
					"league": league.rawValue,
					"teamId": teamId,
					"teamSlug": teamSlug,
				]
			)
		} catch {
			// Optimistic UI updates automatically via Convex subscription.
		}
	}

	func signIn(with provider: ProviderToken.Provider) async throws {
		let token = try await fetchProviderToken(provider)
		auth.prepare(token)
		let result = await client.login()
		switch result {
		case .success:
			isSignedIn = true
		case .failure(let error):
			throw error
		}
	}

	func connect(with provider: ProviderToken.Provider) async throws {
		let token = try await fetchProviderToken(provider)
		var args: [String: ConvexEncodable?] = [
			"provider": token.provider.rawValue,
			"idToken": token.idToken,
			"nonce": token.nonce,
		]
		if let name = token.name { args["name"] = name }
		do {
			let _: ConnectResult = try await client.action(
				"nativeSignIn:connectWithIdToken",
				with: args
			)
		} catch let error as ClientError {
			throw AuthFailure.refused(ProviderRefusal.describe(error, provider))
		}
	}

	func signOut() async {
		await client.logout()
		isSignedIn = false
		currentUser = nil
		favorites = []
		isDeveloper = false
	}

	func deleteAccount(confirmation: String) async throws {
		try await client.mutation(
			"account:deleteAccount",
			with: ["confirmation": confirmation]
		)
		auth.clearLocalSession()
		await client.logout()
		isSignedIn = false
		currentUser = nil
		favorites = []
		isDeveloper = false
	}

	private func fetchProviderToken(_ provider: ProviderToken.Provider) async throws -> ProviderToken {
		switch provider {
		case .apple:
			return try await AppleSignIn.token()
		case .google:
			return try await GoogleAccount.token()
		}
	}

	private func restoreSavedSession() {
		guard auth.savedUserId != nil else { return }
		Task {
			let result = await client.loginFromCache()
			if case .success = result {
				isSignedIn = true
			}
		}
	}

	private func wireSubscriptions() {
		cancellables.removeAll()
		guard !serverURL.isEmpty else { return }

		client.authState
			.receive(on: DispatchQueue.main)
			.sink { [weak self] state in
				guard let self else { return }
				switch state {
				case .authenticated:
					self.isSignedIn = true
				case .unauthenticated:
					self.isSignedIn = false
					self.currentUser = nil
					self.favorites = []
					self.isDeveloper = false
				case .loading:
					break
				}
			}
			.store(in: &cancellables)

		client
			.subscribe(to: "app:requirements", yielding: AppRequirements.self)
			.receive(on: DispatchQueue.main)
			.sink(
				receiveCompletion: { _ in },
				receiveValue: { [weak self] req in
					self?.isConnected = true
					self?.minimumBuild = req.minimumSportsballIosBuild
				}
			)
			.store(in: &cancellables)

		client
			.subscribe(to: "auth:getCurrentUser", yielding: UserProfile?.self)
			.receive(on: DispatchQueue.main)
			.sink(
				receiveCompletion: { _ in },
				receiveValue: { [weak self] profile in
					self?.currentUser = profile
					if profile != nil { self?.isSignedIn = true }
				}
			)
			.store(in: &cancellables)

		client
			.subscribe(to: "favorites:getUserFavorites", yielding: [FavoriteTeam].self)
			.receive(on: DispatchQueue.main)
			.sink(
				receiveCompletion: { _ in },
				receiveValue: { [weak self] favs in
					self?.favorites = favs
				}
			)
			.store(in: &cancellables)

		client
			.subscribe(to: "app:developer", yielding: Bool.self)
			.receive(on: DispatchQueue.main)
			.sink(
				receiveCompletion: { _ in },
				receiveValue: { [weak self] dev in
					self?.isDeveloper = dev
				}
			)
			.store(in: &cancellables)

		for league in League.allCases {
			client
				.subscribe(
					to: "seasons:getCurrentName",
					with: ["league": league.rawValue],
					yielding: String?.self
				)
				.receive(on: DispatchQueue.main)
				.sink(
					receiveCompletion: { _ in },
					receiveValue: { [weak self] seasonName in
						if let seasonName, !seasonName.isEmpty {
							self?.currentSeasons[league] = seasonName
						}
					}
				)
				.store(in: &cancellables)
		}
	}

	private static func url(for target: BackendTarget) -> String {
		#if DEBUG
		switch target {
		case .worktree:
			return builtInServerURL.isEmpty ? stagingServerURL : builtInServerURL
		case .staging:
			return stagingServerURL.isEmpty ? builtInServerURL : stagingServerURL
		}
		#else
		return builtInServerURL
		#endif
	}

	static func compareBuild(_ current: String, isOlderThan minimum: String) -> Bool {
		let a = current.split(separator: ".").map { Int($0) ?? 0 }
		let b = minimum.split(separator: ".").map { Int($0) ?? 0 }
		let count = max(a.count, b.count)
		for i in 0..<count {
			let av = i < a.count ? a[i] : 0
			let bv = i < b.count ? b[i] : 0
			if av != bv { return av < bv }
		}
		return false
	}
}

private struct ConnectResult: Decodable {
	let status: String
}
