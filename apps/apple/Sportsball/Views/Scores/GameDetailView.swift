import ConvexMobile
import SwiftUI

struct GameDetailView: View {
	@EnvironmentObject private var session: AppSession
	@Environment(\.colorScheme) private var colorScheme
	@Environment(\.scenePhase) private var scenePhase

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

	private var syncTaskKey: String {
		"\(session.serverURL)|\(league.rawValue)|\(espnGameId)|\(scenePhase == .active)|\(details != nil)"
	}

	var body: some View {
		Group {
			if let details {
				ScrollView {
					VStack(spacing: 0) {
						scoreboardHeader(details)

						VStack(spacing: 14) {
							SBSegmentedBar(options: SectionTab.allCases, selection: $selectedTab)
								.padding(.horizontal, 14)

							switch selectedTab {
							case .boxScore:
								boxScoreSection(details)
							case .teamStats:
								teamStatsSection(details)
							case .injuries:
								injuriesSection(details)
							}
						}
						.padding(.vertical, 14)
					}
				}
				.background(SBTheme.background(colorScheme))
				.refreshable {
					await LiveScoreSync.syncSingleGame(
						client: session.client,
						league: league,
						game: details.game,
						force: true
					)
				}
			} else if notFound {
				ContentUnavailableView(
					"Game Not Found",
					systemImage: "sportscourt",
					description: Text("This game is no longer available.")
				)
				.background(SBTheme.background(colorScheme))
			} else {
				ProgressView("Loading game…")
					.tint(SBTheme.accent)
					.frame(maxWidth: .infinity, maxHeight: .infinity)
					.background(SBTheme.background(colorScheme))
			}
		}
		.navigationTitle(navigationTitle)
		.navigationBarTitleDisplayMode(.inline)
		.task(id: "\(session.serverURL)|\(league.rawValue)|\(espnGameId)") {
			await subscribeGameDetails()
		}
		.task(id: syncTaskKey) {
			guard scenePhase == .active, details != nil else { return }
			await runLiveSyncLoop()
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

	// MARK: - Web-Matched Full-Bleed Header

	private func scoreboardHeader(_ details: GameDetailsResponse) -> some View {
		let game = details.game
		return VStack(spacing: 12) {
			HStack(alignment: .center, spacing: 6) {
				headerTeamColumn(
					team: details.awayTeam,
					record: game.awayTeamRecord ?? details.awayTeam?.recordString,
					season: game.season
				)

				VStack(spacing: 6) {
					if game.eventStatus != "scheduled",
					   let awayScore = game.awayScore,
					   let homeScore = game.homeScore {
						HStack(spacing: 8) {
							Text("\(awayScore.intValue)")
								.font(.system(size: 34, weight: .bold, design: .monospaced))
								.foregroundStyle(game.isCompleted && awayScore < homeScore ? SBTheme.mutedText(colorScheme) : Color.primary)
							Text("—")
								.font(.system(size: 20, weight: .bold))
								.foregroundStyle(SBTheme.mutedText(colorScheme).opacity(0.6))
							Text("\(homeScore.intValue)")
								.font(.system(size: 34, weight: .bold, design: .monospaced))
								.foregroundStyle(game.isCompleted && homeScore < awayScore ? SBTheme.mutedText(colorScheme) : Color.primary)
						}
						.lineLimit(1)
						.minimumScaleFactor(0.75)
					} else {
						Text(GameDay.shortDate(ms: game.scheduledStart))
							.font(.system(size: 14, weight: .semibold, design: .monospaced))
							.foregroundStyle(SBTheme.mutedText(colorScheme))
					}

					GameStatusBadge(
						eventStatus: game.eventStatus,
						statusDetail: game.statusDetail,
						scheduledStart: game.scheduledStart
					)

					if let series = details.seriesRecord {
						Text("Series \(series.away)–\(series.home)")
							.font(.system(size: 11, weight: .semibold, design: .monospaced))
							.foregroundStyle(SBTheme.mutedText(colorScheme))
					}
				}
				.frame(minWidth: 126)

				headerTeamColumn(
					team: details.homeTeam,
					record: game.homeTeamRecord ?? details.homeTeam?.recordString,
					season: game.season
				)
			}
			.padding(.horizontal, 10)

			if let venue = game.venue, !venue.isEmpty {
				Text(venue)
					.font(.system(size: 11))
					.foregroundStyle(SBTheme.mutedText(colorScheme))
					.lineLimit(1)
					.padding(.horizontal, 16)
			}
		}
		.padding(.vertical, 16)
		.frame(maxWidth: .infinity)
		.background(SBTheme.card(colorScheme))
		.overlay(alignment: .bottom) {
			Rectangle().fill(SBTheme.border(colorScheme)).frame(height: 1)
		}
	}

	@ViewBuilder
	private func headerTeamColumn(team: TeamDoc?, record: String?, season: String) -> some View {
		let teamColor = TeamDirectory.color(
			league: league,
			abbreviation: team?.abbreviation,
			espnTeamId: team?.espnTeamId,
			colorScheme: colorScheme
		)
		let inner = ZStack {
			TeamFlickeringGrid(color: teamColor, fade: .bottom, maxOpacity: 0.55)
				.clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

			VStack(spacing: 5) {
				TeamLogoView(league: league, team: team, size: 46)
				Text(shortTeamName(team))
					.font(.system(size: 14, weight: .bold))
					.lineLimit(1)
					.minimumScaleFactor(0.8)
				if let record, !record.isEmpty {
					Text(record)
						.font(.system(size: 12, weight: .bold, design: .monospaced))
						.foregroundStyle(SBTheme.mutedText(colorScheme))
				}
			}
			.padding(.vertical, 8)
		}
		.frame(maxWidth: .infinity)

		if let team {
			NavigationLink(value: TeamRoute(league: league, espnTeamId: team.espnTeamId, season: season)) {
				inner
			}
			.buttonStyle(.plain)
		} else {
			inner
		}
	}

	private func shortTeamName(_ team: TeamDoc?) -> String {
		guard let team else { return "TBD" }
		if !team.location.isEmpty, team.name.lowercased().hasPrefix(team.location.lowercased() + " ") {
			return String(team.name.dropFirst(team.location.count + 1))
		}
		return team.name
	}

	// MARK: - Box Score

	private func boxScoreSection(_ details: GameDetailsResponse) -> some View {
		let awayLabel = shortTeamName(details.awayTeam)
		let homeLabel = shortTeamName(details.homeTeam)
		let activeEvents = showHomeBoxScore ? details.homePlayerEvents : details.awayPlayerEvents
		let played = activeEvents.filter(\.played)
		let starters = played.filter(\.starter).sorted { $0.minutes > $1.minutes }
		let bench = played.filter { !$0.starter }.sorted { $0.minutes > $1.minutes }

		return VStack(spacing: 12) {
			HStack(spacing: 8) {
				teamToggleButton(
					title: awayLabel,
					team: details.awayTeam,
					selected: !showHomeBoxScore
				) { showHomeBoxScore = false }

				teamToggleButton(
					title: homeLabel,
					team: details.homeTeam,
					selected: showHomeBoxScore
				) { showHomeBoxScore = true }
			}
			.padding(.horizontal, 14)

			if played.isEmpty {
				ContentUnavailableView(
					"No Box Score Yet",
					systemImage: "tablecells",
					description: Text("Player stats will appear automatically once the game tips off.")
				)
				.padding(.top, 24)
			} else {
				SportsballCard {
					VStack(spacing: 0) {
						if !starters.isEmpty {
							boxScoreGroup(title: "Starters", rows: starters, season: details.game.season, isFirst: true)
						}
						if !bench.isEmpty {
							boxScoreGroup(title: "Bench", rows: bench, season: details.game.season, isFirst: starters.isEmpty)
						}
					}
				}
				.padding(.horizontal, 14)
			}
		}
	}

	private func teamToggleButton(title: String, team: TeamDoc?, selected: Bool, action: @escaping () -> Void) -> some View {
		Button(action: action) {
			HStack(spacing: 7) {
				TeamLogoView(league: league, team: team, size: 20)
				Text(title)
					.font(.system(size: 13, weight: .semibold))
					.lineLimit(1)
			}
			.frame(maxWidth: .infinity)
			.padding(.vertical, 8)
			.background(selected ? SBTheme.card(colorScheme) : SBTheme.muted(colorScheme), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
			.overlay(
				RoundedRectangle(cornerRadius: 8, style: .continuous)
					.stroke(selected ? SBTheme.accent.opacity(0.85) : SBTheme.border(colorScheme), lineWidth: selected ? 1.5 : 1)
			)
		}
		.buttonStyle(.plain)
	}

	private func boxScoreGroup(title: String, rows: [PlayerEventDoc], season: String, isFirst: Bool) -> some View {
		ScrollView(.horizontal, showsIndicators: false) {
			VStack(alignment: .leading, spacing: 0) {
				HStack(spacing: 8) {
					Text(title)
						.font(.system(size: 11, weight: .semibold))
						.tracking(0.8)
						.textCase(.uppercase)
						.foregroundStyle(SBTheme.mutedText(colorScheme))
						.frame(width: 132, alignment: .leading)
					statHeader("MIN", width: 32)
					statHeader("PTS", width: 34)
					statHeader("REB", width: 32)
					statHeader("AST", width: 32)
					statHeader("FG", width: 46)
					statHeader("3PT", width: 42)
					statHeader("FT", width: 42)
					statHeader("STL", width: 30)
					statHeader("BLK", width: 30)
					statHeader("TO", width: 28)
					statHeader("+/-", width: 36)
				}
				.padding(.horizontal, 12)
				.padding(.vertical, 9)
				.background(SBTheme.mutedBand(colorScheme))
				.overlay(alignment: .top) {
					if !isFirst {
						Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
					}
				}
				.overlay(alignment: .bottom) {
					Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
				}

				ForEach(Array(rows.enumerated()), id: \.element.id) { idx, row in
					if idx > 0 {
						Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
					}
					boxScoreRow(row, season: season)
				}
			}
		}
	}

	private func statHeader(_ label: String, width: CGFloat) -> some View {
		Text(label)
			.font(.system(size: 10, weight: .semibold, design: .monospaced))
			.foregroundStyle(SBTheme.mutedText(colorScheme))
			.frame(width: width, alignment: .trailing)
	}

	private func boxScoreRow(_ row: PlayerEventDoc, season: String) -> some View {
		HStack(spacing: 8) {
			Group {
				if let player = row.player {
					NavigationLink(value: PlayerRoute(league: league, espnPlayerId: player.espnPlayerId, season: season)) {
						HStack(spacing: 4) {
							Text(player.shortName)
								.font(.system(size: 13, weight: .medium))
								.foregroundStyle(.primary)
								.lineLimit(1)
							if let pos = player.position, !pos.isEmpty {
								Text(pos)
									.font(.system(size: 10, design: .monospaced))
									.foregroundStyle(SBTheme.mutedText(colorScheme))
							}
						}
						.frame(width: 132, alignment: .leading)
					}
					.buttonStyle(.plain)
				} else {
					Text("Player")
						.font(.system(size: 13))
						.frame(width: 132, alignment: .leading)
				}
			}

			statCell("\(row.minutes.intValue)", width: 32)
			statCell("\(row.points.intValue)", width: 34, bold: true)
			statCell("\(row.totalRebounds.intValue)", width: 32)
			statCell("\(row.assists.intValue)", width: 32)
			statCell("\(row.fieldGoalsMade.intValue)-\(row.fieldGoalsAttempted.intValue)", width: 46)
			statCell("\(row.threePointMade.intValue)-\(row.threePointAttempted.intValue)", width: 42)
			statCell("\(row.freeThrowsMade.intValue)-\(row.freeThrowsAttempted.intValue)", width: 42)
			statCell("\(row.steals.intValue)", width: 30)
			statCell("\(row.blocks.intValue)", width: 30)
			statCell("\(row.turnovers.intValue)", width: 28)
			statCell(row.plusMinus.map { $0.signedInt } ?? "—", width: 36)
		}
		.padding(.horizontal, 12)
		.padding(.vertical, 9)
	}

	private func statCell(_ value: String, width: CGFloat, bold: Bool = false) -> some View {
		Text(value)
			.font(.system(size: 12, weight: bold ? .bold : .regular, design: .monospaced))
			.foregroundStyle(bold ? Color.primary : SBTheme.mutedText(colorScheme))
			.frame(width: width, alignment: .trailing)
	}

	// MARK: - Web-Matched Team Stats Comparison

	@ViewBuilder
	private func teamStatsSection(_ details: GameDetailsResponse) -> some View {
		if let away = details.awayTeamEvent, let home = details.homeTeamEvent {
			let awayColor = TeamDirectory.color(league: league, abbreviation: details.awayTeam?.abbreviation, espnTeamId: details.awayTeam?.espnTeamId, colorScheme: colorScheme)
			let homeColor = TeamDirectory.color(league: league, abbreviation: details.homeTeam?.abbreviation, espnTeamId: details.homeTeam?.espnTeamId, colorScheme: colorScheme)

			SportsballCard {
				VStack(spacing: 0) {
					HStack {
						HStack(spacing: 7) {
							TeamLogoView(league: league, team: details.awayTeam, size: 22)
							Text(details.awayTeam?.abbreviation ?? "AWY")
								.font(.system(size: 13, weight: .bold, design: .monospaced))
						}
						Spacer()
						HStack(spacing: 7) {
							Text(details.homeTeam?.abbreviation ?? "HME")
								.font(.system(size: 13, weight: .bold, design: .monospaced))
							TeamLogoView(league: league, team: details.homeTeam, size: 22)
						}
					}
					.padding(.horizontal, 14)
					.padding(.vertical, 10)

					SBSectionBand(title: "Shooting")
					VStack(spacing: 14) {
						comparisonRow("FG%", awayVal: away.fieldGoalPct, homeVal: home.fieldGoalPct, awayText: away.fieldGoalPct.pctString, homeText: home.fieldGoalPct.pctString, awaySub: "\(away.fieldGoalsMade.intValue)/\(away.fieldGoalsAttempted.intValue)", homeSub: "\(home.fieldGoalsMade.intValue)/\(home.fieldGoalsAttempted.intValue)", awayColor: awayColor, homeColor: homeColor)
						comparisonRow("3P%", awayVal: away.threePointPct, homeVal: home.threePointPct, awayText: away.threePointPct.pctString, homeText: home.threePointPct.pctString, awaySub: "\(away.threePointMade.intValue)/\(away.threePointAttempted.intValue)", homeSub: "\(home.threePointMade.intValue)/\(home.threePointAttempted.intValue)", awayColor: awayColor, homeColor: homeColor)
						comparisonRow("FT%", awayVal: away.freeThrowPct, homeVal: home.freeThrowPct, awayText: away.freeThrowPct.pctString, homeText: home.freeThrowPct.pctString, awaySub: "\(away.freeThrowsMade.intValue)/\(away.freeThrowsAttempted.intValue)", homeSub: "\(home.freeThrowsMade.intValue)/\(home.freeThrowsAttempted.intValue)", awayColor: awayColor, homeColor: homeColor)
					}
					.padding(14)

					SBSectionBand(title: "Box Stats")
					VStack(spacing: 14) {
						comparisonRow("Rebounds", awayVal: away.totalRebounds, homeVal: home.totalRebounds, awayText: "\(away.totalRebounds.intValue)", homeText: "\(home.totalRebounds.intValue)", awaySub: "\(away.offensiveRebounds.intValue) OFF", homeSub: "\(home.offensiveRebounds.intValue) OFF", awayColor: awayColor, homeColor: homeColor)
						comparisonRow("Assists", awayVal: away.assists, homeVal: home.assists, awayText: "\(away.assists.intValue)", homeText: "\(home.assists.intValue)", awayColor: awayColor, homeColor: homeColor)
						comparisonRow("Steals", awayVal: away.steals, homeVal: home.steals, awayText: "\(away.steals.intValue)", homeText: "\(home.steals.intValue)", awayColor: awayColor, homeColor: homeColor)
						comparisonRow("Blocks", awayVal: away.blocks, homeVal: home.blocks, awayText: "\(away.blocks.intValue)", homeText: "\(home.blocks.intValue)", awayColor: awayColor, homeColor: homeColor)
						comparisonRow("Turnovers", awayVal: away.turnovers, homeVal: home.turnovers, awayText: "\(away.turnovers.intValue)", homeText: "\(home.turnovers.intValue)", awayColor: awayColor, homeColor: homeColor, lowerIsBetter: true)
					}
					.padding(14)

					if away.pointsInPaint != nil || away.offensiveRating != nil {
						SBSectionBand(title: "Scoring & Pace")
						VStack(spacing: 14) {
							if let aPaint = away.pointsInPaint, let hPaint = home.pointsInPaint {
								comparisonRow("Points in Paint", awayVal: aPaint, homeVal: hPaint, awayText: "\(aPaint.intValue)", homeText: "\(hPaint.intValue)", awayColor: awayColor, homeColor: homeColor)
							}
							if let aFast = away.fastBreakPoints, let hFast = home.fastBreakPoints {
								comparisonRow("Fast Break", awayVal: aFast, homeVal: hFast, awayText: "\(aFast.intValue)", homeText: "\(hFast.intValue)", awayColor: awayColor, homeColor: homeColor)
							}
							if let aOrtg = away.offensiveRating, let hOrtg = home.offensiveRating {
								comparisonRow("Off. Rating", awayVal: aOrtg, homeVal: hOrtg, awayText: aOrtg.oneDecimal, homeText: hOrtg.oneDecimal, awayColor: awayColor, homeColor: homeColor)
							}
							if let aPace = away.pace, let hPace = home.pace {
								comparisonRow("Pace", awayVal: aPace, homeVal: hPace, awayText: aPace.oneDecimal, homeText: hPace.oneDecimal, awayColor: awayColor, homeColor: homeColor)
							}
						}
						.padding(14)
					}
				}
			}
			.padding(.horizontal, 14)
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
		awaySub: String? = nil,
		homeSub: String? = nil,
		awayColor: Color,
		homeColor: Color,
		lowerIsBetter: Bool = false
	) -> some View {
		let total = max(awayVal + homeVal, 0.0001)
		let awayRatio = max(0.06, min(0.94, awayVal / total))
		let awayWins = lowerIsBetter ? awayVal < homeVal : awayVal > homeVal
		let homeWins = lowerIsBetter ? homeVal < awayVal : homeVal > awayVal

		return VStack(spacing: 6) {
			HStack(alignment: .center) {
				VStack(alignment: .leading, spacing: 1) {
					statValuePill(awayText, highlight: awayWins)
					if let awaySub {
						Text(awaySub)
							.font(.system(size: 10, design: .monospaced))
							.foregroundStyle(SBTheme.mutedText(colorScheme))
							.padding(.horizontal, 6)
					}
				}

				Spacer()

				Text(title)
					.font(.system(size: 11, weight: .semibold))
					.tracking(0.6)
					.textCase(.uppercase)
					.foregroundStyle(SBTheme.mutedText(colorScheme))

				Spacer()

				VStack(alignment: .trailing, spacing: 1) {
					statValuePill(homeText, highlight: homeWins)
					if let homeSub {
						Text(homeSub)
							.font(.system(size: 10, design: .monospaced))
							.foregroundStyle(SBTheme.mutedText(colorScheme))
							.padding(.horizontal, 6)
					}
				}
			}

			GeometryReader { geo in
				ZStack {
					HStack(spacing: 2) {
						Rectangle()
							.fill(awayColor)
							.frame(width: max(8, (geo.size.width - 2) * awayRatio))
						Rectangle()
							.fill(homeColor)
					}
					LinearGradient(
						colors: [
							Color.clear,
							colorScheme == .dark ? Color.black.opacity(0.38) : Color.white.opacity(0.28),
						],
						startPoint: .top,
						endPoint: .bottom
					)
				}
				.clipShape(Capsule())
				.overlay(Capsule().stroke(SBTheme.border(colorScheme), lineWidth: 1.5))
			}
			.frame(height: 13)
		}
	}

	private func statValuePill(_ text: String, highlight: Bool) -> some View {
		Text(text)
			.font(.system(size: 13, weight: highlight ? .bold : .medium, design: .monospaced))
			.foregroundStyle(highlight ? Color.primary : SBTheme.mutedText(colorScheme))
			.padding(.horizontal, 7)
			.padding(.vertical, 2)
			.background(
				highlight ? Color.primary.opacity(0.08) : Color.clear,
				in: Capsule()
			)
			.overlay(
				Capsule().stroke(highlight ? SBTheme.border(colorScheme) : Color.clear, lineWidth: 1)
			)
	}

	// MARK: - Injuries

	private func injuriesSection(_ details: GameDetailsResponse) -> some View {
		VStack(spacing: 12) {
			injuryTeamCard(team: details.awayTeam, report: awayInjuries, season: details.game.season)
			injuryTeamCard(team: details.homeTeam, report: homeInjuries, season: details.game.season)
		}
		.padding(.horizontal, 14)
	}

	private func injuryTeamCard(team: TeamDoc?, report: TeamInjuriesResponse?, season: String) -> some View {
		SportsballCard {
			VStack(alignment: .leading, spacing: 0) {
				HStack(spacing: 8) {
					TeamLogoView(league: league, team: team, size: 22)
					Text(team?.fullName ?? "Team")
						.font(.system(size: 14, weight: .bold))
					Spacer()
					if let count = report?.players.count {
						Text("\(count)")
							.font(.system(size: 12, weight: .semibold, design: .monospaced))
							.foregroundStyle(SBTheme.mutedText(colorScheme))
					}
				}
				.padding(12)

				if let report {
					if report.players.isEmpty {
						Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
						Text(report.updatedAt == nil ? "Injury report not available." : "No players listed on the injury report.")
							.font(.system(size: 13))
							.foregroundStyle(SBTheme.mutedText(colorScheme))
							.padding(12)
					} else {
						ForEach(report.players) { item in
							Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
							injuryRow(item, season: season)
								.padding(12)
						}
					}
				} else {
					ProgressView()
						.tint(SBTheme.accent)
						.frame(maxWidth: .infinity)
						.padding(14)
				}
			}
		}
	}

	@ViewBuilder
	private func injuryRow(_ item: InjuryEntry, season: String) -> some View {
		let rowContent = VStack(alignment: .leading, spacing: 4) {
			HStack {
				Text(item.name)
					.font(.system(size: 13, weight: .semibold))
					.foregroundStyle(.primary)
				if let pos = item.position, !pos.isEmpty {
					Text(pos)
						.font(.system(size: 11, design: .monospaced))
						.foregroundStyle(SBTheme.mutedText(colorScheme))
				}
				Spacer()
				InjuryStatusBadge(status: item.status)
			}
			if let desc = item.shortComment ?? item.description, !desc.isEmpty {
				Text(desc)
					.font(.system(size: 12))
					.foregroundStyle(SBTheme.mutedText(colorScheme))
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

	// MARK: - Subscriptions & Live Sync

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
		} catch {}
	}

	private func runLiveSyncLoop() async {
		while !Task.isCancelled {
			if let currentGame = details?.game {
				await LiveScoreSync.syncSingleGame(
					client: session.client,
					league: league,
					game: currentGame
				)
			}
			try? await Task.sleep(for: .seconds(LiveScoreSync.refreshIntervalSeconds))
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
