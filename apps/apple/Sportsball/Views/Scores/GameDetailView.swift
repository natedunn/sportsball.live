import ConvexMobile
import SwiftUI

struct GameDetailView: View {
	@EnvironmentObject private var session: AppSession
	@Environment(\.colorScheme) private var colorScheme

	let league: League
	let espnGameId: String

	enum SectionTab: String, CaseIterable, Identifiable {
		case boxScore = "Box Score"
		case teamStats = "Team Stats"
		case injuries = "Injuries"
		var id: String { rawValue }
	}

	@State private var details: GameDetailsResponse?
	@State private var notFound = false
	@State private var selectedTab: SectionTab = .boxScore
	@State private var showHomeBoxScore = false
	@State private var awayInjuries: TeamInjuriesResponse?
	@State private var homeInjuries: TeamInjuriesResponse?

	var body: some View {
		Group {
			if let details {
				ScrollView {
					VStack(spacing: 16) {
						scoreboardHeader(details)

						Picker("Section", selection: $selectedTab) {
							ForEach(SectionTab.allCases) { tab in
								Text(tab.rawValue).tag(tab)
							}
						}
						.pickerStyle(.segmented)
						.padding(.horizontal, 16)

						switch selectedTab {
						case .boxScore:
							boxScoreSection(details)
						case .teamStats:
							teamStatsSection(details)
						case .injuries:
							injuriesSection(details)
						}
					}
					.padding(.vertical, 12)
				}
				.background(Color(.systemGroupedBackground))
			} else if notFound {
				ContentUnavailableView(
					"Game Not Found",
					systemImage: "sportscourt",
					description: Text("This game is no longer available.")
				)
			} else {
				ProgressView("Loading game…")
					.frame(maxWidth: .infinity, maxHeight: .infinity)
			}
		}
		.navigationTitle(navigationTitle)
		.navigationBarTitleDisplayMode(.inline)
		.task(id: "\(session.serverURL)|\(league.rawValue)|\(espnGameId)") {
			await subscribeGameDetails()
		}
		.task(id: details?.awayTeam?.espnTeamId ?? "") {
			guard let teamId = details?.awayTeam?.espnTeamId, !teamId.isEmpty else { return }
			await subscribeInjuries(espnTeamId: teamId, isHome: false)
		}
		.task(id: details?.homeTeam?.espnTeamId ?? "") {
			guard let teamId = details?.homeTeam?.espnTeamId, !teamId.isEmpty else { return }
			await subscribeInjuries(espnTeamId: teamId, isHome: true)
		}
	}

	private var navigationTitle: String {
		guard let away = details?.awayTeam?.abbreviation,
			  let home = details?.homeTeam?.abbreviation else {
			return "Game"
		}
		return "\(away) @ \(home)"
	}

	// MARK: - Header

	private func scoreboardHeader(_ details: GameDetailsResponse) -> some View {
		let game = details.game
		return VStack(spacing: 14) {
			HStack(alignment: .center) {
				headerTeamColumn(
					team: details.awayTeam,
					record: game.awayTeamRecord ?? details.awayTeam?.recordString,
					season: game.season
				)

				VStack(spacing: 6) {
					GameStatusBadge(
						eventStatus: game.eventStatus,
						statusDetail: game.statusDetail,
						scheduledStart: game.scheduledStart
					)

					if game.eventStatus != "scheduled",
					   let awayScore = game.awayScore,
					   let homeScore = game.homeScore {
						HStack(spacing: 10) {
							Text("\(awayScore.intValue)")
								.font(.system(size: 32, weight: .bold, design: .rounded))
								.foregroundStyle(game.isCompleted && awayScore < homeScore ? .secondary : .primary)
							Text("–")
								.font(.title3)
								.foregroundStyle(.tertiary)
							Text("\(homeScore.intValue)")
								.font(.system(size: 32, weight: .bold, design: .rounded))
								.foregroundStyle(game.isCompleted && homeScore < awayScore ? .secondary : .primary)
						}
						.monospacedDigit()
					} else {
						Text(GameDay.shortDate(ms: game.scheduledStart))
							.font(.subheadline.weight(.medium))
							.foregroundStyle(.secondary)
					}

					if let series = details.seriesRecord {
						Text("Series: \(series.away) – \(series.home)")
							.font(.caption2.weight(.semibold))
							.foregroundStyle(.secondary)
					}
				}
				.frame(minWidth: 112)

				headerTeamColumn(
					team: details.homeTeam,
					record: game.homeTeamRecord ?? details.homeTeam?.recordString,
					season: game.season
				)
			}

			if let venue = game.venue, !venue.isEmpty {
				Text("\(venue) • \(GameDay.fullDateTime(ms: game.scheduledStart))")
					.font(.caption)
					.foregroundStyle(.secondary)
					.multilineTextAlignment(.center)
			}
		}
		.padding(16)
		.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
		.padding(.horizontal, 16)
	}

	@ViewBuilder
	private func headerTeamColumn(team: TeamDoc?, record: String?, season: String) -> some View {
		if let team {
			NavigationLink(value: TeamRoute(league: league, espnTeamId: team.espnTeamId, season: season)) {
				VStack(spacing: 6) {
					TeamLogoView(league: league, team: team, size: 48)
					Text(team.abbreviation)
						.font(.headline.weight(.bold))
					if let record, !record.isEmpty {
						Text(record)
							.font(.caption)
							.foregroundStyle(.secondary)
							.monospacedDigit()
					}
				}
				.frame(maxWidth: .infinity)
			}
			.buttonStyle(.plain)
		} else {
			VStack(spacing: 6) {
				TeamLogoView(league: league, team: nil, size: 48)
				Text("TBD")
					.font(.headline)
			}
			.frame(maxWidth: .infinity)
		}
	}

	// MARK: - Box Score

	private func boxScoreSection(_ details: GameDetailsResponse) -> some View {
		let awayName = details.awayTeam?.name ?? "Away"
		let homeName = details.homeTeam?.name ?? "Home"
		let activeEvents = showHomeBoxScore ? details.homePlayerEvents : details.awayPlayerEvents
		let played = activeEvents.filter(\.played)
		let starters = played.filter(\.starter).sorted { $0.minutes > $1.minutes }
		let bench = played.filter { !$0.starter }.sorted { $0.minutes > $1.minutes }

		return VStack(spacing: 12) {
			Picker("Team", selection: $showHomeBoxScore) {
				Text(awayName).tag(false)
				Text(homeName).tag(true)
			}
			.pickerStyle(.segmented)
			.padding(.horizontal, 16)

			if played.isEmpty {
				ContentUnavailableView(
					"No Box Score Yet",
					systemImage: "tablecells",
					description: Text("Player stats will appear automatically once the game tips off.")
				)
				.padding(.top, 24)
			} else {
				VStack(spacing: 0) {
					if !starters.isEmpty {
						boxScoreGroup(title: "Starters", rows: starters, season: details.game.season)
					}
					if !bench.isEmpty {
						Divider()
						boxScoreGroup(title: "Bench", rows: bench, season: details.game.season)
					}
				}
				.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
				.padding(.horizontal, 16)
			}
		}
	}

	private func boxScoreGroup(title: String, rows: [PlayerEventDoc], season: String) -> some View {
		ScrollView(.horizontal, showsIndicators: false) {
			VStack(alignment: .leading, spacing: 0) {
				HStack(spacing: 8) {
					Text(title)
						.font(.caption.weight(.bold))
						.foregroundStyle(.secondary)
						.textCase(.uppercase)
						.frame(width: 132, alignment: .leading)
					statHeader("MIN", width: 34)
					statHeader("PTS", width: 34)
					statHeader("REB", width: 34)
					statHeader("AST", width: 34)
					statHeader("FG", width: 46)
					statHeader("3PT", width: 44)
					statHeader("FT", width: 42)
					statHeader("STL", width: 32)
					statHeader("BLK", width: 32)
					statHeader("TO", width: 30)
					statHeader("+/-", width: 36)
				}
				.padding(.horizontal, 12)
				.padding(.vertical, 10)
				.background(Color(.tertiarySystemGroupedBackground).opacity(0.6))

				ForEach(rows) { row in
					Divider()
					boxScoreRow(row, season: season)
				}
			}
		}
	}

	private func statHeader(_ label: String, width: CGFloat) -> some View {
		Text(label)
			.font(.caption2.weight(.semibold))
			.foregroundStyle(.secondary)
			.frame(width: width, alignment: .trailing)
	}

	private func boxScoreRow(_ row: PlayerEventDoc, season: String) -> some View {
		HStack(spacing: 8) {
			Group {
				if let player = row.player {
					NavigationLink(value: PlayerRoute(league: league, espnPlayerId: player.espnPlayerId, season: season)) {
						HStack(spacing: 4) {
							Text(player.shortName)
								.font(.subheadline.weight(.medium))
								.foregroundStyle(.primary)
								.lineLimit(1)
							if let pos = player.position, !pos.isEmpty {
								Text(pos)
									.font(.caption2)
									.foregroundStyle(.tertiary)
							}
						}
						.frame(width: 132, alignment: .leading)
					}
					.buttonStyle(.plain)
				} else {
					Text("Player")
						.font(.subheadline)
						.frame(width: 132, alignment: .leading)
				}
			}

			statCell("\(row.minutes.intValue)", width: 34)
			statCell("\(row.points.intValue)", width: 34, bold: true)
			statCell("\(row.totalRebounds.intValue)", width: 34)
			statCell("\(row.assists.intValue)", width: 34)
			statCell("\(row.fieldGoalsMade.intValue)-\(row.fieldGoalsAttempted.intValue)", width: 46)
			statCell("\(row.threePointMade.intValue)-\(row.threePointAttempted.intValue)", width: 44)
			statCell("\(row.freeThrowsMade.intValue)-\(row.freeThrowsAttempted.intValue)", width: 42)
			statCell("\(row.steals.intValue)", width: 32)
			statCell("\(row.blocks.intValue)", width: 32)
			statCell("\(row.turnovers.intValue)", width: 30)
			statCell(row.plusMinus.map { $0.signedInt } ?? "—", width: 36)
		}
		.padding(.horizontal, 12)
		.padding(.vertical, 9)
	}

	private func statCell(_ value: String, width: CGFloat, bold: Bool = false) -> some View {
		Text(value)
			.font(.caption.weight(bold ? .bold : .regular))
			.monospacedDigit()
			.foregroundStyle(bold ? .primary : .secondary)
			.frame(width: width, alignment: .trailing)
	}

	// MARK: - Team Stats

	@ViewBuilder
	private func teamStatsSection(_ details: GameDetailsResponse) -> some View {
		if let away = details.awayTeamEvent, let home = details.homeTeamEvent {
			let awayColor = TeamDirectory.color(league: league, abbreviation: details.awayTeam?.abbreviation, espnTeamId: details.awayTeam?.espnTeamId, colorScheme: colorScheme)
			let homeColor = TeamDirectory.color(league: league, abbreviation: details.homeTeam?.abbreviation, espnTeamId: details.homeTeam?.espnTeamId, colorScheme: colorScheme)

			VStack(spacing: 12) {
				HStack {
					HStack(spacing: 6) {
						TeamLogoView(league: league, team: details.awayTeam, size: 22)
						Text(details.awayTeam?.abbreviation ?? "AWY")
							.font(.subheadline.weight(.bold))
					}
					Spacer()
					HStack(spacing: 6) {
						Text(details.homeTeam?.abbreviation ?? "HME")
							.font(.subheadline.weight(.bold))
						TeamLogoView(league: league, team: details.homeTeam, size: 22)
					}
				}
				.padding(.bottom, 4)

				comparisonRow("FG%", awayVal: away.fieldGoalPct, homeVal: home.fieldGoalPct, awayText: "\(away.fieldGoalsMade.intValue)/\(away.fieldGoalsAttempted.intValue) (\(away.fieldGoalPct.pctString))", homeText: "\(home.fieldGoalsMade.intValue)/\(home.fieldGoalsAttempted.intValue) (\(home.fieldGoalPct.pctString))", awayColor: awayColor, homeColor: homeColor)
				comparisonRow("3P%", awayVal: away.threePointPct, homeVal: home.threePointPct, awayText: "\(away.threePointMade.intValue)/\(away.threePointAttempted.intValue) (\(away.threePointPct.pctString))", homeText: "\(home.threePointMade.intValue)/\(home.threePointAttempted.intValue) (\(home.threePointPct.pctString))", awayColor: awayColor, homeColor: homeColor)
				comparisonRow("FT%", awayVal: away.freeThrowPct, homeVal: home.freeThrowPct, awayText: "\(away.freeThrowsMade.intValue)/\(away.freeThrowsAttempted.intValue) (\(away.freeThrowPct.pctString))", homeText: "\(home.freeThrowsMade.intValue)/\(home.freeThrowsAttempted.intValue) (\(home.freeThrowPct.pctString))", awayColor: awayColor, homeColor: homeColor)
				comparisonRow("Rebounds", awayVal: away.totalRebounds, homeVal: home.totalRebounds, awayText: "\(away.totalRebounds.intValue)", homeText: "\(home.totalRebounds.intValue)", awayColor: awayColor, homeColor: homeColor)
				comparisonRow("Off. Rebounds", awayVal: away.offensiveRebounds, homeVal: home.offensiveRebounds, awayText: "\(away.offensiveRebounds.intValue)", homeText: "\(home.offensiveRebounds.intValue)", awayColor: awayColor, homeColor: homeColor)
				comparisonRow("Assists", awayVal: away.assists, homeVal: home.assists, awayText: "\(away.assists.intValue)", homeText: "\(home.assists.intValue)", awayColor: awayColor, homeColor: homeColor)
				comparisonRow("Steals", awayVal: away.steals, homeVal: home.steals, awayText: "\(away.steals.intValue)", homeText: "\(home.steals.intValue)", awayColor: awayColor, homeColor: homeColor)
				comparisonRow("Blocks", awayVal: away.blocks, homeVal: home.blocks, awayText: "\(away.blocks.intValue)", homeText: "\(home.blocks.intValue)", awayColor: awayColor, homeColor: homeColor)
				comparisonRow("Turnovers", awayVal: away.turnovers, homeVal: home.turnovers, awayText: "\(away.turnovers.intValue)", homeText: "\(home.turnovers.intValue)", awayColor: awayColor, homeColor: homeColor, lowerIsBetter: true)

				if let aPaint = away.pointsInPaint, let hPaint = home.pointsInPaint {
					comparisonRow("Points in Paint", awayVal: aPaint, homeVal: hPaint, awayText: "\(aPaint.intValue)", homeText: "\(hPaint.intValue)", awayColor: awayColor, homeColor: homeColor)
				}
				if let aFast = away.fastBreakPoints, let hFast = home.fastBreakPoints {
					comparisonRow("Fast Break Pts", awayVal: aFast, homeVal: hFast, awayText: "\(aFast.intValue)", homeText: "\(hFast.intValue)", awayColor: awayColor, homeColor: homeColor)
				}
				if let aOrtg = away.offensiveRating, let hOrtg = home.offensiveRating {
					comparisonRow("Offensive Rating", awayVal: aOrtg, homeVal: hOrtg, awayText: aOrtg.oneDecimal, homeText: hOrtg.oneDecimal, awayColor: awayColor, homeColor: homeColor)
				}
				if let aPace = away.pace, let hPace = home.pace {
					comparisonRow("Pace", awayVal: aPace, homeVal: hPace, awayText: aPace.oneDecimal, homeText: hPace.oneDecimal, awayColor: awayColor, homeColor: homeColor)
				}
			}
			.padding(16)
			.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
			.padding(.horizontal, 16)
		} else {
			ContentUnavailableView(
				"No Team Stats Yet",
				systemImage: "chart.bar",
				description: Text("Team comparison stats appear once the game begins.")
			)
			.padding(.top, 24)
		}
	}

	private func comparisonRow(
		_ title: String,
		awayVal: Double,
		homeVal: Double,
		awayText: String,
		homeText: String,
		awayColor: Color,
		homeColor: Color,
		lowerIsBetter: Bool = false
	) -> some View {
		let total = max(awayVal + homeVal, 0.0001)
		let awayRatio = max(0.05, min(0.95, awayVal / total))
		let awayBetter = lowerIsBetter ? awayVal < homeVal : awayVal > homeVal
		let homeBetter = lowerIsBetter ? homeVal < awayVal : homeVal > awayVal

		return VStack(spacing: 5) {
			HStack {
				Text(awayText)
					.font(.caption.weight(awayBetter ? .bold : .regular))
					.monospacedDigit()
				Spacer()
				Text(title)
					.font(.caption.weight(.medium))
					.foregroundStyle(.secondary)
				Spacer()
				Text(homeText)
					.font(.caption.weight(homeBetter ? .bold : .regular))
					.monospacedDigit()
			}
			GeometryReader { geo in
				HStack(spacing: 3) {
					Capsule()
						.fill(awayBetter ? awayColor : awayColor.opacity(0.35))
						.frame(width: max(6, (geo.size.width - 3) * awayRatio))
					Capsule()
						.fill(homeBetter ? homeColor : homeColor.opacity(0.35))
				}
			}
			.frame(height: 6)
		}
	}

	// MARK: - Injuries

	private func injuriesSection(_ details: GameDetailsResponse) -> some View {
		VStack(spacing: 14) {
			injuryTeamCard(
				team: details.awayTeam,
				report: awayInjuries,
				season: details.game.season
			)
			injuryTeamCard(
				team: details.homeTeam,
				report: homeInjuries,
				season: details.game.season
			)
		}
		.padding(.horizontal, 16)
	}

	private func injuryTeamCard(team: TeamDoc?, report: TeamInjuriesResponse?, season: String) -> some View {
		VStack(alignment: .leading, spacing: 10) {
			HStack(spacing: 8) {
				TeamLogoView(league: league, team: team, size: 24)
				Text(team?.fullName ?? "Team")
					.font(.headline)
				Spacer()
				if let count = report?.players.count {
					Text("\(count)")
						.font(.caption.weight(.semibold))
						.foregroundStyle(.secondary)
				}
			}

			if let report {
				if report.players.isEmpty {
					Text(report.updatedAt == nil ? "Injury report not available." : "No players listed on the injury report.")
						.font(.subheadline)
						.foregroundStyle(.secondary)
				} else {
					ForEach(report.players) { item in
						Divider()
						injuryRow(item, season: season)
					}
				}
			} else {
				ProgressView()
					.frame(maxWidth: .infinity, alignment: .center)
					.padding(.vertical, 8)
			}
		}
		.padding(14)
		.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
	}

	@ViewBuilder
	private func injuryRow(_ item: InjuryEntry, season: String) -> some View {
		let rowContent = VStack(alignment: .leading, spacing: 4) {
			HStack {
				Text(item.name)
					.font(.subheadline.weight(.semibold))
					.foregroundStyle(.primary)
				if let pos = item.position, !pos.isEmpty {
					Text(pos)
						.font(.caption)
						.foregroundStyle(.secondary)
				}
				Spacer()
				InjuryStatusBadge(status: item.status)
			}
			if let desc = item.shortComment ?? item.description, !desc.isEmpty {
				Text(desc)
					.font(.caption)
					.foregroundStyle(.secondary)
					.fixedSize(horizontal: false, vertical: true)
			}
		}

		if let playerId = item.espnPlayerId, !playerId.isEmpty {
			NavigationLink(value: PlayerRoute(league: league, espnPlayerId: playerId, season: season)) {
				rowContent
			}
			.buttonStyle(.plain)
		} else {
			rowContent
		}
	}

	// MARK: - Subscriptions

	private func subscribeGameDetails() async {
		details = nil
		notFound = false
		let queryName = "\(league.convexPrefix)/queries:getGameDetails"
		let stream = session.client
			.subscribe(
				to: queryName,
				with: ["espnGameId": espnGameId],
				yielding: GameDetailsResponse?.self
			)
			.values

		do {
			for try await value in stream {
				if Task.isCancelled { break }
				if let value {
					details = value
					notFound = false
				} else {
					notFound = true
				}
			}
		} catch {
			// Retain current view state on transient reconnect.
		}
	}

	private func subscribeInjuries(espnTeamId: String, isHome: Bool) async {
		let stream = session.client
			.subscribe(
				to: "injuries:getTeamInjuries",
				with: ["league": league.rawValue, "espnTeamId": espnTeamId],
				yielding: TeamInjuriesResponse.self
			)
			.values

		do {
			for try await value in stream {
				if Task.isCancelled { break }
				if isHome {
					homeInjuries = value
				} else {
					awayInjuries = value
				}
			}
		} catch {}
	}
}
