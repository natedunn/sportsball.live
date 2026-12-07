import Combine
import ConvexMobile
import Foundation

enum League: String, CaseIterable, Identifiable {
	case nba = "NBA"
	case wnba = "WNBA"
	case gleague = "G League"

	var id: String { rawValue }
}

enum BackendTarget: String, CaseIterable, Identifiable {
	case worktree = "This worktree"
	case staging = "Staging"

	var id: String { rawValue }
}

private struct AppRequirements: Decodable {
	let minimumSportsballIosBuild: String?
}

@MainActor
final class AppSession: ObservableObject {
	private static let selectedBackendKey = "debugSelectedBackend"

	static let builtInServerURL: String =
		Bundle.main.object(forInfoDictionaryKey: "SportsballConvexURL") as? String ?? ""

	static let stagingServerURL: String =
		Bundle.main.object(forInfoDictionaryKey: "SportsballStagingURL") as? String ?? ""

	static let marketingVersion: String =
		Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"

	static let buildNumber: String =
		Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"

	@Published var league: League = .nba
	@Published private(set) var backendTarget: BackendTarget = .worktree
	@Published private(set) var serverURL: String
	@Published private(set) var client: ConvexClient
	@Published private(set) var minimumBuild: String?
	@Published private(set) var isConnected: Bool = false

	private var requirementsSub: AnyCancellable?

	var requiresUpdate: Bool {
		guard let minBuild = minimumBuild, !minBuild.isEmpty else { return false }
		return Self.compareBuild(Self.buildNumber, isOlderThan: minBuild)
	}

	init() {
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
		self.backendTarget = initialTarget
		self.serverURL = initialURL
		self.client = ConvexClient(deploymentUrl: initialURL)
		subscribeToRequirements()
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
		minimumBuild = nil
		client = ConvexClient(deploymentUrl: nextURL)
		subscribeToRequirements()
	}
	#endif

	private func subscribeToRequirements() {
		requirementsSub?.cancel()
		guard !serverURL.isEmpty else { return }
		requirementsSub = client
			.subscribe(to: "app:requirements", yielding: AppRequirements.self)
			.receive(on: DispatchQueue.main)
			.sink(
				receiveCompletion: { _ in },
				receiveValue: { [weak self] req in
					self?.isConnected = true
					self?.minimumBuild = req.minimumSportsballIosBuild
				}
			)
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

	/// Compares dotted numeric build numbers (e.g. "261207.0015" vs "261207.15").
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
