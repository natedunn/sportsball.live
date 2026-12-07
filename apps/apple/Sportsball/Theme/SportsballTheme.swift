import ConvexMobile
import SwiftUI

// MARK: - Sportsball Web-Matched Design Tokens

enum SBTheme {
	static let accent = Color(red: 0.976, green: 0.451, blue: 0.086) // #F97316 / oklch(0.666 0.179 55.934)

	static func background(_ scheme: ColorScheme) -> Color {
		scheme == .dark ? Color.black : Color.white
	}

	static func card(_ scheme: ColorScheme) -> Color {
		scheme == .dark ? Color(white: 0.07) : Color(white: 0.992)
	}

	static func cardFrame(_ scheme: ColorScheme) -> Color {
		scheme == .dark ? Color(white: 0.125) : Color(white: 0.955)
	}

	static func muted(_ scheme: ColorScheme) -> Color {
		scheme == .dark ? Color(white: 0.12) : Color(white: 0.96)
	}

	static func mutedBand(_ scheme: ColorScheme) -> Color {
		scheme == .dark ? Color.white.opacity(0.045) : Color.black.opacity(0.03)
	}

	static func border(_ scheme: ColorScheme) -> Color {
		scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.10)
	}

	static func subtleBorder(_ scheme: ColorScheme) -> Color {
		scheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.07)
	}

	static func mutedText(_ scheme: ColorScheme) -> Color {
		scheme == .dark ? Color.white.opacity(0.58) : Color.black.opacity(0.52)
	}
}

// MARK: - Double-Framed Sportsball Card (matches apps/web/src/components/ui/card.tsx)

struct SportsballCard<Content: View>: View {
	@Environment(\.colorScheme) private var colorScheme
	private let content: Content

	init(@ViewBuilder content: () -> Content) {
		self.content = content()
	}

	var body: some View {
		content
			.frame(maxWidth: .infinity)
			.background(SBTheme.card(colorScheme))
			.clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
			.overlay(
				RoundedRectangle(cornerRadius: 9, style: .continuous)
					.stroke(SBTheme.border(colorScheme), lineWidth: 1)
			)
			.padding(6)
			.background(SBTheme.cardFrame(colorScheme))
			.clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
			.overlay(
				RoundedRectangle(cornerRadius: 14, style: .continuous)
					.stroke(SBTheme.border(colorScheme), lineWidth: 1)
			)
	}
}

// MARK: - Uppercase Section Header Band (matches StandingsTable & StatComparisonGroup)

struct SBSectionBand: View {
	@Environment(\.colorScheme) private var colorScheme
	let title: String
	var topBorder: Bool = true

	var body: some View {
		HStack {
			Text(title)
				.font(.system(size: 11, weight: .semibold))
				.tracking(0.8)
				.textCase(.uppercase)
				.foregroundStyle(SBTheme.mutedText(colorScheme))
			Spacer()
		}
		.padding(.horizontal, 12)
		.padding(.vertical, 8)
		.background(SBTheme.mutedBand(colorScheme))
		.overlay(alignment: .top) {
			if topBorder {
				Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
			}
		}
		.overlay(alignment: .bottom) {
			Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
		}
	}
}

// MARK: - Sportsball Tab Bar (Crisp web-style pill bar)

struct SBSegmentedBar<Option: Hashable & Identifiable & RawRepresentable>: View where Option.RawValue == String {
	@Environment(\.colorScheme) private var colorScheme
	let options: [Option]
	@Binding var selection: Option

	var body: some View {
		HStack(spacing: 3) {
			ForEach(options) { option in
				let isSelected = selection == option
				Button {
					withAnimation(.snappy(duration: 0.2)) {
						selection = option
					}
				} label: {
					Text(option.rawValue)
						.font(.subheadline.weight(isSelected ? .semibold : .medium))
						.foregroundStyle(isSelected ? Color.primary : SBTheme.mutedText(colorScheme))
						.frame(maxWidth: .infinity)
						.padding(.vertical, 7)
						.background {
							if isSelected {
								RoundedRectangle(cornerRadius: 7, style: .continuous)
									.fill(SBTheme.card(colorScheme))
									.overlay(
										RoundedRectangle(cornerRadius: 7, style: .continuous)
											.stroke(SBTheme.border(colorScheme), lineWidth: 1)
									)
							}
						}
				}
				.buttonStyle(.plain)
			}
		}
		.padding(3)
		.background(SBTheme.muted(colorScheme), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
		.overlay(
			RoundedRectangle(cornerRadius: 9, style: .continuous)
				.stroke(SBTheme.subtleBorder(colorScheme), lineWidth: 1)
		)
	}
}

// MARK: - Team Flickering Grid (matches apps/web/src/components/team-flickering-grid.tsx)

struct TeamFlickeringGrid: View {
	enum FadeDirection {
		case topLeft    // away side on scoreboard
		case topRight   // home side on scoreboard
		case bottom     // hero banners & game detail header
	}

	@Environment(\.colorScheme) private var colorScheme

	let color: Color
	let fade: FadeDirection
	var maxOpacity: Double = 0.65
	var squareSize: CGFloat = 4
	var gap: CGFloat = 6

	var body: some View {
		TimelineView(.periodic(from: .now, by: 0.55)) { timeline in
			let tick = Int(timeline.date.timeIntervalSince1970 / 0.55)
			Canvas { context, size in
				let step = squareSize + gap
				let cols = Int(ceil(size.width / step))
				let rows = Int(ceil(size.height / step))
				for row in 0..<rows {
					for col in 0..<cols {
						// Deterministic pseudo-random per cell; ~14% of cells subtly shift each tick
						let baseHash = Self.hash(col: col, row: row, salt: 17)
						let changeGate = Self.hash(col: col, row: row, salt: tick &+ 91) % 7 == 0
						let levelHash = changeGate
							? Self.hash(col: col, row: row, salt: tick &+ 313)
							: baseHash
						let normalized = Double(levelHash % 100) / 100.0
						let alpha = (0.12 + normalized * 0.88) * maxOpacity
						let rect = CGRect(
							x: CGFloat(col) * step,
							y: CGFloat(row) * step,
							width: squareSize,
							height: squareSize
						)
						context.fill(Path(rect), with: .color(color.opacity(alpha)))
					}
				}
			}
		}
		.overlay {
			fadeOverlay
		}
		.allowsHitTesting(false)
	}

	private var fadeOverlay: some View {
		let cardColor = SBTheme.card(colorScheme)
		let startPoint: UnitPoint
		let endPoint: UnitPoint
		switch fade {
		case .topLeft:
			startPoint = .bottomTrailing
			endPoint = .topLeading
		case .topRight:
			startPoint = .bottomLeading
			endPoint = .topTrailing
		case .bottom:
			startPoint = .top
			endPoint = .bottom
		}
		return LinearGradient(
			stops: [
				.init(color: cardColor, location: 0.0),
				.init(color: cardColor.opacity(0.95), location: 0.42),
				.init(color: cardColor.opacity(0.15), location: 1.0),
			],
			startPoint: startPoint,
			endPoint: endPoint
		)
	}

	private static func hash(col: Int, row: Int, salt: Int) -> Int {
		var x = (col &* 374761393) &+ (row &* 668265263) &+ (salt &* 2147483647)
		x = (x ^ (x >> 13)) &* 1274126177
		return abs(x ^ (x >> 16))
	}
}

// MARK: - Live Score Sync (matches apps/web/src/lib/shared/sync.server.ts)

enum LiveScoreSync {
	static let refreshIntervalSeconds: UInt64 = 15

	private static let liveStatuses: Set<String> = [
		"in_progress",
		"halftime",
		"end_of_period",
		"overtime",
	]

	static func shouldSync(
		eventStatus: String,
		scheduledStart: Double,
		lastFetchedAt: Double?,
		nowMs: Double = Date().timeIntervalSince1970 * 1000.0,
		force: Bool = false
	) -> Bool {
		if !force, let lastFetchedAt, nowMs - lastFetchedAt < 15_000 {
			return false
		}
		if liveStatuses.contains(eventStatus) {
			return true
		}
		if eventStatus == "scheduled" {
			let minutesFromTipoff = (nowMs - scheduledStart) / 60_000.0
			return minutesFromTipoff >= -90 && minutesFromTipoff <= 360
		}
		return false
	}

	static func syncGames(
		client: ConvexClientWithAuth<AuthTokens>,
		league: League,
		games: [ScoreboardGame],
		force: Bool = false
	) async {
		let nowMs = Date().timeIntervalSince1970 * 1000.0
		let ids = games
			.filter {
				shouldSync(
					eventStatus: $0.eventStatus,
					scheduledStart: $0.scheduledStart,
					lastFetchedAt: $0.lastFetchedAt,
					nowMs: nowMs,
					force: force
				)
			}
			.map(\.espnGameId)

		guard !ids.isEmpty else { return }
		let actionName = "\(league.convexPrefix)/actions:requestGameSync"

		await withTaskGroup(of: Void.self) { group in
			for gameId in Set(ids) {
				group.addTask {
					do {
						let _: EmptyActionResponse? = try await client.action(
							actionName,
							with: ["espnGameId": gameId]
						)
					} catch {
						// Ignore transient sync failures; next 15s tick retries.
					}
				}
			}
		}
	}

	static func syncSingleGame(
		client: ConvexClientWithAuth<AuthTokens>,
		league: League,
		game: GameEventDoc,
		force: Bool = false
	) async {
		guard shouldSync(
			eventStatus: game.eventStatus,
			scheduledStart: game.scheduledStart,
			lastFetchedAt: game.lastFetchedAt,
			force: force
		) else { return }

		let actionName = "\(league.convexPrefix)/actions:requestGameSync"
		do {
			let _: EmptyActionResponse? = try await client.action(
				actionName,
				with: ["espnGameId": game.espnGameId]
			)
		} catch {}
	}
}

private struct EmptyActionResponse: Decodable {}
