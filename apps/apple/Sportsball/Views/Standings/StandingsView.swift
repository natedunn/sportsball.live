import ConvexMobile
import SwiftUI

struct StandingsView: View {
	@EnvironmentObject private var session: AppSession
	@Environment(\.colorScheme) private var colorScheme

	enum Mode: String, CaseIterable, Identifiable {
		case standings = "Standings"
		case playoffs = "Playoffs"
		case leaders = "Leaders"
		var id: String { rawValue }
	}

	enum ConferenceFilter: String, CaseIterable, Identifiable {
		case east = "East"
		case west = "West"
		case league = "League"
		var id: String { rawValue }
	}

	enum LeaderStat: String, CaseIterable, Identifiable {
		case pointsPerGame = "PPG"
		case reboundsPerGame = "RPG"
		case assistsPerGame = "APG"
		case stealsPerGame = "SPG"
		case blocksPerGame = "BPG"
		case fieldGoalPct = "FG%"

		var id: String { rawValue }

		var queryKey: String {
			switch self {
			case .pointsPerGame: "pointsPerGame"
			case .reboundsPerGame: "reboundsPerGame"
			case .assistsPerGame: "assistsPerGame"
			case .stealsPerGame: "stealsPerGame"
			case .blocksPerGame: "blocksPerGame"
			case .fieldGoalPct: "fieldGoalPct"
			}
		}

		func formattedValue(for player: LeaderPlayer) -> String {
			switch self {
			case .pointsPerGame: (player.pointsPerGame ?? 0).oneDecimal
			case .reboundsPerGame: (player.reboundsPerGame ?? 0).oneDecimal
			case .assistsPerGame: (player.assistsPerGame ?? 0).oneDecimal
			case .stealsPerGame: (player.stealsPerGame ?? 0).oneDecimal
			case .blocksPerGame: (player.blocksPerGame ?? 0).oneDecimal
			case .fieldGoalPct: (player.fieldGoalPct ?? 0).pctString
			}
		}
	}

	@State private var mode: Mode = .standings
	@State private var conference: ConferenceFilter = .east
	@State private var leaderStat: LeaderStat = .pointsPerGame

	@State private var standings: StandingsResponse?
	@State private var bracket: PlayoffBracketResponse?
	@State private var leaders: [LeaderPlayer]?

	private var season: String { session.currentSeason(for: session.league) }

	var body: some View {
		NavigationStack {
			VStack(spacing: 0) {
				SBSegmentedBar(options: Mode.allCases, selection: $mode)
					.padding(.horizontal, 14)
					.padding(.vertical, 10)
					.background(SBTheme.background(colorScheme))

				Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)

				Group {
					switch mode {
					case .standings:
						standingsContent
					case .playoffs:
						playoffsContent
					case .leaders:
						leadersContent
					}
				}
				.frame(maxWidth: .infinity, maxHeight: .infinity)
			}
			.background(SBTheme.background(colorScheme))
			.navigationTitle("Standings")
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .topBarLeading) {
					Text(season)
						.font(.system(size: 12, weight: .semibold, design: .monospaced))
						.foregroundStyle(SBTheme.mutedText(colorScheme))
				}
				ToolbarItem(placement: .topBarTrailing) {
					LeaguePickerMenu()
				}
			}
			.sportsballNavigationDestinations()
			.task(id: "\(session.serverURL)|\(session.league.rawValue)|\(season)|standings") {
				await subscribeStandings()
			}
			.task(id: "\(session.serverURL)|\(session.league.rawValue)|\(season)|playoffs|\(mode == .playoffs)") {
				guard mode == .playoffs else { return }
				await subscribePlayoffs()
			}
			.task(id: "\(session.serverURL)|\(session.league.rawValue)|\(season)|leaders|\(leaderStat.queryKey)|\(mode == .leaders)") {
				guard mode == .leaders else { return }
				await subscribeLeaders()
			}
		}
	}

	// MARK: - Standings Table (matches apps/web/src/components/standings/standings-table.tsx)

	@ViewBuilder
	private var standingsContent: some View {
		if let standings {
			let hasTwoConferences = !standings.eastern.isEmpty && !standings.western.isEmpty
			let teams = displayedTeams(from: standings, hasTwoConferences: hasTwoConferences)

			ScrollView {
				VStack(spacing: 12) {
					if hasTwoConferences {
						SBSegmentedBar(options: ConferenceFilter.allCases, selection: $conference)
							.padding(.horizontal, 14)
					}

					if teams.isEmpty {
						ContentUnavailableView(
							"No Standings Yet",
							systemImage: "list.number",
							description: Text("Standings for the \(season) \(session.league.displayName) season aren't available yet.")
						)
						.padding(.top, 40)
					} else {
						SportsballCard {
							VStack(spacing: 0) {
								standingsHeaderRow
								ForEach(Array(teams.enumerated()), id: \.element.id) { index, team in
									if let sectionTitle = sectionBandBefore(index: index, conference: conference, hasTwoConferences: hasTwoConferences) {
										SBSectionBand(title: sectionTitle, topBorder: index > 0)
									} else if index > 0 {
										Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
									}

									NavigationLink(value: TeamRoute(league: session.league, espnTeamId: team.espnTeamId, season: season)) {
										standingsRow(rank: index + 1, team: team)
									}
									.buttonStyle(.plain)
								}
							}
						}
						.padding(.horizontal, 14)
					}
				}
				.padding(.vertical, 12)
			}
		} else {
			ProgressView("Loading standings…")
				.tint(SBTheme.accent)
		}
	}

	private var standingsHeaderRow: some View {
		HStack(spacing: 6) {
			Text("#")
				.frame(width: 22, alignment: .leading)
			Text("TEAM")
				.frame(maxWidth: .infinity, alignment: .leading)
			Text("W-L")
				.frame(width: 44, alignment: .trailing)
			Text("PCT")
				.frame(width: 38, alignment: .trailing)
			Text("GB")
				.frame(width: 30, alignment: .trailing)
			Text("L10")
				.frame(width: 34, alignment: .trailing)
			Text("STRK")
				.frame(width: 34, alignment: .trailing)
		}
		.font(.system(size: 10, weight: .semibold, design: .monospaced))
		.foregroundStyle(SBTheme.mutedText(colorScheme))
		.padding(.horizontal, 12)
		.padding(.vertical, 9)
		.background(SBTheme.mutedBand(colorScheme))
		.overlay(alignment: .bottom) {
			Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
		}
	}

	private func standingsRow(rank: Int, team: TeamDoc) -> some View {
		let isFav = session.isFavorite(league: session.league, teamId: team.espnTeamId)
		return HStack(spacing: 6) {
			Text("\(rank)")
				.font(.system(size: 12, weight: .medium, design: .monospaced))
				.foregroundStyle(SBTheme.mutedText(colorScheme))
				.frame(width: 22, alignment: .leading)

			HStack(spacing: 7) {
				TeamLogoView(league: session.league, team: team, size: 22)
				Text(team.abbreviation)
					.font(.system(size: 13, weight: .bold, design: .monospaced))
					.frame(width: 34, alignment: .leading)
				Text(shortTeamName(team))
					.font(.system(size: 12))
					.foregroundStyle(SBTheme.mutedText(colorScheme))
					.lineLimit(1)
				if isFav {
					Image(systemName: "star.fill")
						.font(.system(size: 9))
						.foregroundStyle(SBTheme.accent)
				}
			}
			.frame(maxWidth: .infinity, alignment: .leading)

			Text(team.recordString)
				.font(.system(size: 12, weight: .semibold, design: .monospaced))
				.frame(width: 44, alignment: .trailing)

			Text(team.computedWinPct.winPctString)
				.font(.system(size: 12, design: .monospaced))
				.foregroundStyle(SBTheme.mutedText(colorScheme))
				.frame(width: 38, alignment: .trailing)

			Text(team.gamesBack == "0" ? "-" : (team.gamesBack ?? "-"))
				.font(.system(size: 12, design: .monospaced))
				.foregroundStyle(SBTheme.mutedText(colorScheme))
				.frame(width: 30, alignment: .trailing)

			Text(team.last10 ?? "-")
				.font(.system(size: 12, design: .monospaced))
				.foregroundStyle(SBTheme.mutedText(colorScheme))
				.frame(width: 34, alignment: .trailing)

			Text(team.streak ?? "-")
				.font(.system(size: 12, weight: .semibold, design: .monospaced))
				.foregroundStyle(streakColor(team.streak))
				.frame(width: 34, alignment: .trailing)
		}
		.padding(.horizontal, 12)
		.padding(.vertical, 10)
	}

	private func shortTeamName(_ team: TeamDoc) -> String {
		if !team.location.isEmpty, team.name.lowercased().hasPrefix(team.location.lowercased() + " ") {
			return String(team.name.dropFirst(team.location.count + 1))
		}
		return team.name
	}

	private func displayedTeams(from standings: StandingsResponse, hasTwoConferences: Bool) -> [TeamDoc] {
		if !hasTwoConferences {
			return (standings.eastern + standings.western).sorted {
				if $0.computedWinPct != $1.computedWinPct { return $0.computedWinPct > $1.computedWinPct }
				return $0.wins > $1.wins
			}
		}
		switch conference {
		case .east: return standings.eastern
		case .west: return standings.western
		case .league:
			return (standings.eastern + standings.western).sorted { lhs, rhs in
				if let lr = lhs.leagueRank, let rr = rhs.leagueRank, lr != rr {
					return lr < rr
				}
				if lhs.computedWinPct != rhs.computedWinPct {
					return lhs.computedWinPct > rhs.computedWinPct
				}
				return lhs.wins > rhs.wins
			}
		}
	}

	private func sectionBandBefore(index: Int, conference: ConferenceFilter, hasTwoConferences: Bool) -> String? {
		guard hasTwoConferences else { return nil }
		switch session.league {
		case .nba:
			guard conference == .east || conference == .west else { return nil }
			if index == 6 { return "Play-In Tournament" }
			if index == 10 { return "Out of Playoffs" }
			return nil
		case .wnba:
			guard conference == .league else { return nil }
			if index == 8 { return "Out of Playoffs" }
			return nil
		case .gleague:
			guard conference == .east || conference == .west else { return nil }
			if index == 0 { return "First Round Bye" }
			if index == 2 { return "Playoff Bound" }
			if index == 8 { return "Out of Playoffs" }
			return nil
		}
	}

	private func streakColor(_ streak: String?) -> Color {
		guard let streak else { return SBTheme.mutedText(colorScheme) }
		if streak.hasPrefix("W") { return .green }
		if streak.hasPrefix("L") { return .red }
		return SBTheme.mutedText(colorScheme)
	}

	// MARK: - Playoffs

	private struct PlayoffSeries: Identifiable {
		let id: String
		let highTeam: PlayoffBracketTeam
		let lowTeam: PlayoffBracketTeam
		let highWins: Int
		let lowWins: Int
		let latestGame: PlayoffBracketGame
		let conferenceLabel: String
	}

	@ViewBuilder
	private var playoffsContent: some View {
		if let bracket {
			let series = buildSeries(from: bracket)
			if series.isEmpty {
				ContentUnavailableView(
					"No Playoff Games Yet",
					systemImage: "trophy",
					description: Text("Playoff series for the \(season) \(session.league.displayName) season will appear once postseason matchups are set.")
				)
			} else {
				ScrollView {
					LazyVStack(spacing: 12) {
						ForEach(series) { item in
							NavigationLink(value: GameRoute(league: session.league, espnGameId: item.latestGame.espnGameId)) {
								playoffSeriesCard(item)
							}
							.buttonStyle(.plain)
						}
					}
					.padding(14)
				}
			}
		} else {
			ProgressView("Loading playoffs…")
				.tint(SBTheme.accent)
		}
	}

	private func buildSeries(from bracket: PlayoffBracketResponse) -> [PlayoffSeries] {
		var grouped: [String: [PlayoffBracketGame]] = [:]
		for game in bracket.games {
			guard let home = game.homeTeam, let away = game.awayTeam else { continue }
			let pair = [home.espnTeamId, away.espnTeamId].sorted().joined(separator: "-")
			grouped[pair, default: []].append(game)
		}

		var result: [PlayoffSeries] = []
		for (pairKey, games) in grouped {
			let sortedGames = games.sorted { $0.scheduledStart < $1.scheduledStart }
			guard let first = sortedGames.first,
				  let latest = sortedGames.last,
				  let t1 = first.homeTeam,
				  let t2 = first.awayTeam else { continue }

			let high: PlayoffBracketTeam
			let low: PlayoffBracketTeam
			if (t1.conferenceRank ?? 99) <= (t2.conferenceRank ?? 99) {
				high = t1
				low = t2
			} else {
				high = t2
				low = t1
			}

			var highWins = 0
			var lowWins = 0
			for g in sortedGames where g.eventStatus == "completed" {
				guard let hs = g.homeScore, let aws = g.awayScore, hs != aws else { continue }
				let winnerId = hs > aws ? g.homeTeam?.espnTeamId : g.awayTeam?.espnTeamId
				if winnerId == high.espnTeamId { highWins += 1 }
				else if winnerId == low.espnTeamId { lowWins += 1 }
			}

			let conf: String
			if let c1 = high.conference, let c2 = low.conference, c1 != c2 {
				conf = "Finals"
			} else {
				conf = high.conference ?? "Playoffs"
			}

			result.append(
				PlayoffSeries(
					id: pairKey,
					highTeam: high,
					lowTeam: low,
					highWins: highWins,
					lowWins: lowWins,
					latestGame: latest,
					conferenceLabel: conf
				)
			)
		}

		return result.sorted { $0.latestGame.scheduledStart > $1.latestGame.scheduledStart }
	}

	private func playoffSeriesCard(_ series: PlayoffSeries) -> some View {
		SportsballCard {
			VStack(spacing: 0) {
				HStack {
					Text(series.conferenceLabel)
						.font(.system(size: 11, weight: .semibold))
						.tracking(0.8)
						.textCase(.uppercase)
						.foregroundStyle(SBTheme.mutedText(colorScheme))
					Spacer()
					Text(GameDay.formatYYYYMMDD(series.latestGame.gameDate))
						.font(.system(size: 11, design: .monospaced))
						.foregroundStyle(SBTheme.mutedText(colorScheme))
				}
				.padding(.horizontal, 12)
				.padding(.vertical, 8)
				.background(SBTheme.mutedBand(colorScheme))

				Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)

				VStack(spacing: 10) {
					playoffTeamRow(team: series.highTeam, wins: series.highWins, leading: series.highWins > series.lowWins)
					playoffTeamRow(team: series.lowTeam, wins: series.lowWins, leading: series.lowWins > series.highWins)
				}
				.padding(12)
			}
		}
	}

	private func playoffTeamRow(team: PlayoffBracketTeam, wins: Int, leading: Bool) -> some View {
		HStack(spacing: 10) {
			if let seed = team.conferenceRank {
				Text("\(seed.intValue)")
					.font(.system(size: 12, weight: .bold, design: .monospaced))
					.foregroundStyle(SBTheme.mutedText(colorScheme))
					.frame(width: 18)
			}
			TeamLogoView(league: session.league, abbreviation: team.abbreviation, espnTeamId: team.espnTeamId, size: 26)
			Text(team.name)
				.font(.system(size: 14, weight: leading ? .bold : .medium))
				.lineLimit(1)
			Spacer()
			Text("\(wins)")
				.font(.system(size: 20, weight: leading ? .bold : .semibold, design: .monospaced))
				.foregroundStyle(leading ? Color.primary : SBTheme.mutedText(colorScheme))
		}
	}

	// MARK: - League Leaders

	private var leadersContent: some View {
		VStack(spacing: 0) {
			ScrollView(.horizontal, showsIndicators: false) {
				HStack(spacing: 8) {
					ForEach(LeaderStat.allCases) { stat in
						let selected = leaderStat == stat
						Button {
							leaderStat = stat
						} label: {
							Text(stat.rawValue)
								.font(.system(size: 12, weight: .bold, design: .monospaced))
								.padding(.horizontal, 13)
								.padding(.vertical, 7)
								.background(
									selected ? SBTheme.accent : SBTheme.card(colorScheme),
									in: RoundedRectangle(cornerRadius: 7, style: .continuous)
								)
								.overlay(
									RoundedRectangle(cornerRadius: 7, style: .continuous)
										.stroke(selected ? SBTheme.accent : SBTheme.border(colorScheme), lineWidth: 1)
								)
								.foregroundStyle(selected ? Color.white : Color.primary)
						}
						.buttonStyle(.plain)
					}
				}
				.padding(.horizontal, 14)
				.padding(.vertical, 10)
			}

			if let leaders {
				if leaders.isEmpty {
					ContentUnavailableView(
						"No Leaders Yet",
						systemImage: "chart.line.uptrend.xyaxis",
						description: Text("Qualified league leaders will appear once enough games have been played.")
					)
				} else {
					ScrollView {
						SportsballCard {
							VStack(spacing: 0) {
								ForEach(Array(leaders.enumerated()), id: \.element.id) { index, player in
									if index > 0 {
										Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
									}
									NavigationLink(value: PlayerRoute(league: session.league, espnPlayerId: player.espnPlayerId, season: season)) {
										HStack(spacing: 12) {
											Text("\(index + 1)")
												.font(.system(size: 12, weight: .bold, design: .monospaced))
												.foregroundStyle(SBTheme.mutedText(colorScheme))
												.frame(width: 22, alignment: .leading)

											PlayerHeadshotView(
												espnPlayerId: player.espnPlayerId,
												name: player.name,
												fallbackURL: player.headshot,
												size: 38
											)

											VStack(alignment: .leading, spacing: 2) {
												Text(player.name)
													.font(.system(size: 14, weight: .semibold))
													.lineLimit(1)
												HStack(spacing: 6) {
													if let team = player.team {
														TeamLogoView(league: session.league, team: team, size: 15)
														Text(team.abbreviation)
															.font(.system(size: 11, weight: .semibold, design: .monospaced))
															.foregroundStyle(SBTheme.mutedText(colorScheme))
													}
													if let pos = player.position, !pos.isEmpty {
														Text("· \(pos)")
															.font(.system(size: 11, design: .monospaced))
															.foregroundStyle(SBTheme.mutedText(colorScheme))
													}
												}
											}

											Spacer()

											VStack(alignment: .trailing, spacing: 1) {
												Text(leaderStat.formattedValue(for: player))
													.font(.system(size: 17, weight: .bold, design: .monospaced))
												Text(leaderStat.rawValue)
													.font(.system(size: 10, weight: .medium, design: .monospaced))
													.foregroundStyle(SBTheme.mutedText(colorScheme))
											}
										}
										.padding(.horizontal, 12)
										.padding(.vertical, 10)
									}
									.buttonStyle(.plain)
								}
							}
						}
						.padding(.horizontal, 14)
						.padding(.bottom, 16)
					}
				}
			} else {
				ProgressView("Loading leaders…")
					.tint(SBTheme.accent)
					.frame(maxWidth: .infinity, maxHeight: .infinity)
			}
		}
	}

	// MARK: - Subscriptions

	private func subscribeStandings() async {
		standings = nil
		let queryName = "\(session.league.convexPrefix)/queries:getStandings"
		let stream = session.client
			.subscribe(
				to: queryName,
				with: ["season": season],
				yielding: StandingsResponse.self
			)
			.values

		do {
			for try await value in stream {
				if Task.isCancelled { break }
				standings = value
			}
		} catch {}
	}

	private func subscribePlayoffs() async {
		bracket = nil
		let queryName = "\(session.league.convexPrefix)/queries:getPlayoffBracket"
		let stream = session.client
			.subscribe(
				to: queryName,
				with: ["season": season],
				yielding: PlayoffBracketResponse.self
			)
			.values

		do {
			for try await value in stream {
				if Task.isCancelled { break }
				bracket = value
			}
		} catch {}
	}

	private func subscribeLeaders() async {
		leaders = nil
		let queryName = "\(session.league.convexPrefix)/queries:getLeagueLeaders"
		let stream = session.client
			.subscribe(
				to: queryName,
				with: ["season": season, "stat": leaderStat.queryKey, "limit": 20],
				yielding: [LeaderPlayer].self
			)
			.values

		do {
			for try await value in stream {
				if Task.isCancelled { break }
				leaders = value
			}
		} catch {}
	}
}
