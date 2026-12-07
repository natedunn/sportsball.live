import SwiftUI

struct TeamLogoView: View {
	@Environment(\.colorScheme) private var colorScheme

	let league: League
	let abbreviation: String
	let espnTeamId: String?
	let slug: String?
	var size: CGFloat = 32

	init(league: League, team: TeamDoc?, size: CGFloat = 32) {
		self.league = league
		self.abbreviation = team?.abbreviation ?? "—"
		self.espnTeamId = team?.espnTeamId
		self.slug = team?.slug
		self.size = size
	}

	init(league: League, abbreviation: String, espnTeamId: String? = nil, slug: String? = nil, size: CGFloat = 32) {
		self.league = league
		self.abbreviation = abbreviation
		self.espnTeamId = espnTeamId
		self.slug = slug
		self.size = size
	}

	private var shouldInvertInDarkMode: Bool {
		league == .nba && (abbreviation.uppercased() == "UTA" || slug?.lowercased() == "utah")
	}

	var body: some View {
		let url = TeamDirectory.logoURL(
			league: league,
			abbreviation: abbreviation,
			espnTeamId: espnTeamId,
			fallbackSlug: slug
		)
		AsyncImage(url: url) { phase in
			switch phase {
			case .success(let image):
				if shouldInvertInDarkMode && colorScheme == .dark {
					image
						.resizable()
						.scaledToFit()
						.colorInvert()
				} else {
					image
						.resizable()
						.scaledToFit()
				}
			default:
				fallbackBadge
			}
		}
		.frame(width: size, height: size)
	}

	private var fallbackBadge: some View {
		let accent = TeamDirectory.color(
			league: league,
			abbreviation: abbreviation,
			espnTeamId: espnTeamId,
			colorScheme: colorScheme
		)
		return ZStack {
			Circle()
				.fill(accent.opacity(0.18))
			Text(String(abbreviation.prefix(3)))
				.font(.system(size: max(9, size * 0.30), weight: .bold, design: .monospaced))
				.foregroundStyle(accent)
				.minimumScaleFactor(0.6)
				.lineLimit(1)
		}
	}
}

struct PlayerHeadshotView: View {
	@Environment(\.colorScheme) private var colorScheme

	let espnPlayerId: String
	let name: String
	let fallbackURL: String?
	var size: CGFloat = 44

	init(espnPlayerId: String, name: String, fallbackURL: String? = nil, size: CGFloat = 44) {
		self.espnPlayerId = espnPlayerId
		self.name = name
		self.fallbackURL = fallbackURL
		self.size = size
	}

	var body: some View {
		let url = TeamDirectory.headshotURL(espnPlayerId: espnPlayerId, fallback: fallbackURL)
		AsyncImage(url: url) { phase in
			switch phase {
			case .success(let image):
				image
					.resizable()
					.scaledToFill()
			default:
				initialsBadge
			}
		}
		.frame(width: size, height: size)
		.background(SBTheme.muted(colorScheme))
		.clipShape(Circle())
		.overlay(Circle().stroke(SBTheme.border(colorScheme), lineWidth: 1))
	}

	private var initialsBadge: some View {
		let initials = name
			.split(separator: " ")
			.prefix(2)
			.compactMap { $0.first.map(String.init) }
			.joined()
		return ZStack {
			Circle().fill(SBTheme.muted(colorScheme))
			Text(initials.isEmpty ? "?" : initials)
				.font(.system(size: max(11, size * 0.34), weight: .semibold, design: .monospaced))
				.foregroundStyle(SBTheme.mutedText(colorScheme))
		}
	}
}

struct LeaguePickerMenu: View {
	@EnvironmentObject private var session: AppSession
	@Environment(\.colorScheme) private var colorScheme

	var body: some View {
		Menu {
			Picker("League", selection: $session.league) {
				ForEach(League.allCases) { league in
					Text(league.displayName).tag(league)
				}
			}
		} label: {
			HStack(spacing: 5) {
				Text(session.league.displayName)
					.font(.system(size: 13, weight: .bold))
					.foregroundStyle(.primary)
				Image(systemName: "chevron.down")
					.font(.system(size: 10, weight: .bold))
					.foregroundStyle(SBTheme.accent)
			}
			.padding(.horizontal, 10)
			.padding(.vertical, 5)
			.background(SBTheme.card(colorScheme), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
			.overlay(
				RoundedRectangle(cornerRadius: 7, style: .continuous)
					.stroke(SBTheme.border(colorScheme), lineWidth: 1)
			)
		}
	}
}

struct GameStatusBadge: View {
	@Environment(\.colorScheme) private var colorScheme
	let eventStatus: String
	let statusDetail: String?
	let scheduledStart: Double

	var body: some View {
		switch eventStatus {
		case "in_progress", "halftime", "end_of_period", "overtime":
			HStack(spacing: 5) {
				Circle()
					.fill(SBTheme.accent)
					.frame(width: 6, height: 6)
				Text(liveText)
					.font(.system(size: 11, weight: .semibold, design: .monospaced))
					.foregroundStyle(SBTheme.accent)
					.lineLimit(1)
			}
		case "completed":
			Text(statusDetail?.isEmpty == false ? statusDetail! : "Final")
				.font(.system(size: 12, weight: .medium))
				.foregroundStyle(SBTheme.mutedText(colorScheme))
				.lineLimit(1)
		case "postponed":
			Text("Postponed")
				.font(.system(size: 12, weight: .semibold))
				.foregroundStyle(.orange)
		case "cancelled":
			Text("Cancelled")
				.font(.system(size: 12, weight: .medium))
				.foregroundStyle(SBTheme.mutedText(colorScheme))
		default:
			Text("Starts \(GameDay.tipOffTime(ms: scheduledStart))")
				.font(.system(size: 12, weight: .medium, design: .monospaced))
				.foregroundStyle(SBTheme.mutedText(colorScheme))
				.lineLimit(1)
		}
	}

	private var liveText: String {
		if let detail = statusDetail, !detail.isEmpty { return detail }
		switch eventStatus {
		case "halftime": return "Halftime"
		case "overtime": return "OT"
		default: return "LIVE"
		}
	}
}

struct InjuryStatusBadge: View {
	let status: String

	var body: some View {
		Text(status)
			.font(.system(size: 10, weight: .bold, design: .monospaced))
			.textCase(.uppercase)
			.foregroundStyle(tintColor)
			.padding(.horizontal, 7)
			.padding(.vertical, 3)
			.background(tintColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
			.overlay(
				RoundedRectangle(cornerRadius: 5, style: .continuous)
					.stroke(tintColor.opacity(0.30), lineWidth: 1)
			)
	}

	private var tintColor: Color {
		let lower = status.lowercased()
		if lower.contains("out") { return .red }
		if lower.contains("doubt") { return .orange }
		if lower.contains("question") || lower.contains("day") { return .yellow }
		return .secondary
	}
}

struct StatRankPill: View {
	let rank: Int
	let totalTeams: Int

	var body: some View {
		let isTop = rank <= 5
		let isBottom = totalTeams >= 10 && rank > totalTeams - 5
		let color: Color = isTop ? .green : (isBottom ? .red : .secondary)
		Text("#\(rank)")
			.font(.system(size: 11, weight: .semibold, design: .monospaced))
			.foregroundStyle(color)
			.padding(.horizontal, 6)
			.padding(.vertical, 2)
			.background(color.opacity(isTop || isBottom ? 0.14 : 0.08), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
	}
}

extension View {
	func sportsballNavigationDestinations() -> some View {
		self
			.navigationDestination(for: GameRoute.self) { route in
				GameDetailView(league: route.league, espnGameId: route.espnGameId)
			}
			.navigationDestination(for: TeamRoute.self) { route in
				TeamDetailView(league: route.league, espnTeamId: route.espnTeamId, seasonOverride: route.season)
			}
			.navigationDestination(for: PlayerRoute.self) { route in
				PlayerDetailView(league: route.league, espnPlayerId: route.espnPlayerId, seasonOverride: route.season)
			}
	}
}
