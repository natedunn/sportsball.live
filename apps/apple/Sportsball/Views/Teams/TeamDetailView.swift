import ConvexMobile
import SwiftUI

struct TeamDetailView: View {
	@EnvironmentObject private var session: AppSession
	@Environment(\.colorScheme) private var colorScheme

	let league: League
	let espnTeamId: String
	let seasonOverride: String?

	enum TabSection: String, CaseIterable, Identifiable {
		case stats = "Stats"
		case schedule = "Schedule"
		case roster = "Roster"
		case injuries = "Injuries"
		var id: String { rawValue }
	}

	@State private var team: TeamDoc?
	@State private var notFound = false
	@State private var schedule: [TeamScheduleGame]?
	@State private var roster: [PlayerDoc]?
	@State private var injuries: TeamInjuriesResponse?
	@State private var selectedTab: TabSection = .stats

	private var season: String {
		seasonOverride ?? session.currentSeason(for: league)
	}

	private var isFavorite: Bool {
		session.isFavorite(league: league, teamId: espnTeamId)
	}

	var body: some View {
		Group {
			if let team {
				ScrollView {
					VStack(spacing: 0) {
						heroBanner(team)

						VStack(spacing: 14) {
							SBSegmentedBar(options: TabSection.allCases, selection: $selectedTab)
								.padding(.horizontal, 14)

							switch selectedTab {
							case .stats:
								statsSection(team)
							case .schedule:
								scheduleSection
							case .roster:
								rosterSection
							case .injuries:
								injuriesSection
							}
						}
						.padding(.vertical, 14)
					}
				}
				.background(SBTheme.background(colorScheme))
			} else if notFound {
				ContentUnavailableView(
					"Team Not Found",
					systemImage: "shield",
					description: Text("No \(season) data found for this team.")
				)
				.background(SBTheme.background(colorScheme))
			} else {
				ProgressView("Loading team…")
					.tint(SBTheme.accent)
					.frame(maxWidth: .infinity, maxHeight: .infinity)
					.background(SBTheme.background(colorScheme))
			}
		}
		.navigationTitle(team?.abbreviation ?? "Team")
		.navigationBarTitleDisplayMode(.inline)
		.toolbar {
			ToolbarItem(placement: .topBarTrailing) {
				Button {
					let slug = team?.slug ?? TeamDirectory.logoSlug(league: league, abbreviation: team?.abbreviation, espnTeamId: espnTeamId)
					Task {
						await session.toggleFavorite(league: league, teamId: espnTeamId, teamSlug: slug)
					}
				} label: {
					Image(systemName: isFavorite ? "star.fill" : "star")
						.foregroundStyle(isFavorite ? SBTheme.accent : Color.primary)
				}
				.accessibilityLabel(isFavorite ? "Remove from favorites" : "Add to favorites")
			}
		}
		.task(id: "\(session.serverURL)|\(league.rawValue)|\(espnTeamId)|\(season)") {
			await subscribeTeam()
		}
		.task(id: team?._id ?? "") {
			guard let teamDocId = team?._id, !teamDocId.isEmpty else { return }
			async let s: Void = subscribeSchedule(teamDocId: teamDocId)
			async let r: Void = subscribeRoster(teamDocId: teamDocId)
			_ = await (s, r)
		}
		.task(id: "\(session.serverURL)|\(league.rawValue)|\(espnTeamId)|injuries") {
			await subscribeInjuries()
		}
	}

	// MARK: - Hero Banner

	private func heroBanner(_ team: TeamDoc) -> some View {
		let accent = TeamDirectory.color(
			league: league,
			abbreviation: team.abbreviation,
			espnTeamId: team.espnTeamId,
			colorScheme: colorScheme
		)
		return ZStack {
			TeamFlickeringGrid(color: accent, fade: .bottom, maxOpacity: 0.55)

			VStack(spacing: 14) {
				HStack(spacing: 14) {
					TeamLogoView(league: league, team: team, size: 58)

					VStack(alignment: .leading, spacing: 4) {
						Text(team.fullName)
							.font(.system(size: 20, weight: .bold))
							.lineLimit(2)

						HStack(spacing: 8) {
							Text(team.recordString)
								.font(.system(size: 16, weight: .bold, design: .monospaced))
							if let rank = team.conferenceRank, let conf = team.conference, !conf.isEmpty {
								Text("· #\(rank.intValue) \(conf.replacingOccurrences(of: " Conference", with: ""))")
									.font(.system(size: 13))
									.foregroundStyle(SBTheme.mutedText(colorScheme))
							}
						}
					}
					Spacer()
				}

				HStack(spacing: 8) {
					if let home = team.homeRecord, !home.isEmpty {
						recordChip(label: "HOME", value: home)
					}
					if let away = team.awayRecord, !away.isEmpty {
						recordChip(label: "AWAY", value: away)
					}
					if let l10 = team.last10, !l10.isEmpty {
						recordChip(label: "L10", value: l10)
					}
					if let streak = team.streak, !streak.isEmpty {
						recordChip(label: "STRK", value: streak)
					}
				}
			}
			.padding(16)
		}
		.frame(maxWidth: .infinity)
		.background(SBTheme.card(colorScheme))
		.overlay(alignment: .bottom) {
			Rectangle().fill(SBTheme.border(colorScheme)).frame(height: 1)
		}
	}

	private func recordChip(label: String, value: String) -> some View {
		VStack(spacing: 2) {
			Text(label)
				.font(.system(size: 10, weight: .semibold, design: .monospaced))
				.foregroundStyle(SBTheme.mutedText(colorScheme))
			Text(value)
				.font(.system(size: 12, weight: .bold, design: .monospaced))
		}
		.frame(maxWidth: .infinity)
		.padding(.vertical, 7)
		.background(SBTheme.card(colorScheme).opacity(0.9), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
		.overlay(
			RoundedRectangle(cornerRadius: 7, style: .continuous)
				.stroke(SBTheme.border(colorScheme), lineWidth: 1)
		)
	}

	// MARK: - Stats

	private func statsSection(_ team: TeamDoc) -> some View {
		let totalTeams = Int((team.rankedTeamCount ?? 30).rounded())
		return SportsballCard {
			VStack(spacing: 0) {
				statGroup(title: "Scoring & Ratings", isFirst: true, rows: [
					("Points / Game", team.pointsFor?.oneDecimal ?? "—", team.rankPpg),
					("Opp Points / Game", team.pointsAgainst?.oneDecimal ?? "—", team.rankOppPpg),
					("Point Margin", team.margin?.signedOneDecimal ?? "—", team.rankMargin),
					("Offensive Rating", team.offensiveRating?.oneDecimal ?? "—", team.rankOrtg),
					("Defensive Rating", team.defensiveRating?.oneDecimal ?? "—", team.rankDrtg),
					("Net Rating", team.netRating?.signedOneDecimal ?? "—", team.rankNetRtg),
					("Pace", team.pace?.oneDecimal ?? "—", team.rankPace),
				], totalTeams: totalTeams)

				statGroup(title: "Shooting", isFirst: false, rows: [
					("Field Goal %", team.fgPct?.pctString ?? "—", team.rankFgPct),
					("3-Point %", team.threePct?.pctString ?? "—", team.rankThreePct),
					("Free Throw %", team.ftPct?.pctString ?? "—", team.rankFtPct),
					("Effective FG%", team.efgPct?.pctString ?? "—", team.rankEfgPct),
					("True Shooting %", team.tsPct?.pctString ?? "—", team.rankTsPct),
				], totalTeams: totalTeams)

				statGroup(title: "Playmaking & Defense", isFirst: false, rows: [
					("Rebounds / Game", team.rpg?.oneDecimal ?? "—", team.rankRpg),
					("Assists / Game", team.apg?.oneDecimal ?? "—", team.rankApg),
					("Turnovers / Game", team.tovPg?.oneDecimal ?? "—", team.rankTov),
					("AST / TO Ratio", team.astToRatio?.oneDecimal ?? "—", team.rankAstToRatio),
					("Steals / Game", team.spg?.oneDecimal ?? "—", team.rankSpg),
					("Blocks / Game", team.bpg?.oneDecimal ?? "—", team.rankBpg),
				], totalTeams: totalTeams)
			}
		}
		.padding(.horizontal, 14)
	}

	private func statGroup(title: String, isFirst: Bool, rows: [(String, String, Double?)], totalTeams: Int) -> some View {
		VStack(alignment: .leading, spacing: 0) {
			SBSectionBand(title: title, topBorder: !isFirst)
			ForEach(Array(rows.enumerated()), id: \.offset) { idx, row in
				if idx > 0 {
					Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
				}
				HStack {
					Text(row.0)
						.font(.system(size: 13))
					Spacer()
					Text(row.1)
						.font(.system(size: 13, weight: .semibold, design: .monospaced))
					if let rank = row.2 {
						StatRankPill(rank: rank.intValue, totalTeams: totalTeams)
							.frame(width: 44, alignment: .trailing)
					}
				}
				.padding(.horizontal, 12)
				.padding(.vertical, 10)
			}
		}
	}

	// MARK: - Schedule

	@ViewBuilder
	private var scheduleSection: some View {
		if let schedule {
			if schedule.isEmpty {
				ContentUnavailableView(
					"No Schedule Yet",
					systemImage: "calendar",
					description: Text("No games found for this team in \(season).")
				)
				.padding(.top, 24)
			} else {
				let upcoming = schedule.filter { !$0.isCompleted }.sorted { $0.scheduledStart < $1.scheduledStart }
				let completed = schedule.filter(\.isCompleted).sorted { $0.scheduledStart > $1.scheduledStart }

				SportsballCard {
					VStack(spacing: 0) {
						if !upcoming.isEmpty {
							SBSectionBand(title: "Upcoming", topBorder: false)
							scheduleRows(upcoming)
						}
						if !completed.isEmpty {
							SBSectionBand(title: "Results", topBorder: !upcoming.isEmpty)
							scheduleRows(completed)
						}
					}
				}
				.padding(.horizontal, 14)
			}
		} else {
			ProgressView("Loading schedule…")
				.tint(SBTheme.accent)
				.padding(.top, 24)
		}
	}

	private func scheduleRows(_ games: [TeamScheduleGame]) -> some View {
		ForEach(Array(games.enumerated()), id: \.element.id) { idx, game in
			if idx > 0 {
				Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
			}
			NavigationLink(value: GameRoute(league: league, espnGameId: game.espnGameId)) {
				HStack(spacing: 10) {
					Text(GameDay.shortDate(ms: game.scheduledStart))
						.font(.system(size: 12, design: .monospaced))
						.foregroundStyle(SBTheme.mutedText(colorScheme))
						.frame(width: 48, alignment: .leading)

					Text(game.isHome ? "vs" : "@")
						.font(.system(size: 11, weight: .semibold, design: .monospaced))
						.foregroundStyle(SBTheme.mutedText(colorScheme))
						.frame(width: 18)

					TeamLogoView(league: league, team: game.opponent, size: 22)

					Text(game.opponent?.name ?? "TBD")
						.font(.system(size: 13, weight: .medium))
						.lineLimit(1)

					Spacer()

					if game.isCompleted, let ts = game.teamScore, let os = game.oppScore {
						let won = ts > os
						HStack(spacing: 5) {
							Text(won ? "W" : "L")
								.font(.system(size: 12, weight: .bold, design: .monospaced))
								.foregroundStyle(won ? .green : .red)
							Text("\(ts.intValue)-\(os.intValue)")
								.font(.system(size: 13, weight: .semibold, design: .monospaced))
						}
					} else {
						GameStatusBadge(
							eventStatus: game.eventStatus,
							statusDetail: game.statusDetail,
							scheduledStart: game.scheduledStart
						)
					}
				}
				.padding(.horizontal, 12)
				.padding(.vertical, 10)
			}
			.buttonStyle(.plain)
		}
	}

	// MARK: - Roster

	@ViewBuilder
	private var rosterSection: some View {
		if let roster {
			if roster.isEmpty {
				ContentUnavailableView(
					"No Roster Available",
					systemImage: "person.3",
					description: Text("Roster information will appear once players are synced.")
				)
				.padding(.top, 24)
			} else {
				let sorted = roster.sorted { ($0.pointsPerGame ?? -1) > ($1.pointsPerGame ?? -1) }
				SportsballCard {
					VStack(spacing: 0) {
						ForEach(Array(sorted.enumerated()), id: \.element.id) { index, player in
							if index > 0 {
								Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
							}
							NavigationLink(value: PlayerRoute(league: league, espnPlayerId: player.espnPlayerId, season: season)) {
								HStack(spacing: 12) {
									PlayerHeadshotView(
										espnPlayerId: player.espnPlayerId,
										name: player.name,
										fallbackURL: player.headshot,
										size: 40
									)
									VStack(alignment: .leading, spacing: 2) {
										Text(player.name)
											.font(.system(size: 14, weight: .semibold))
											.lineLimit(1)
										HStack(spacing: 6) {
											if let jersey = player.jersey, !jersey.isEmpty {
												Text("#\(jersey)")
													.font(.system(size: 11, design: .monospaced))
													.foregroundStyle(SBTheme.mutedText(colorScheme))
											}
											if let pos = player.position, !pos.isEmpty {
												Text(pos)
													.font(.system(size: 11, design: .monospaced))
													.foregroundStyle(SBTheme.mutedText(colorScheme))
											}
											if let height = player.height, !height.isEmpty {
												Text("· \(height)")
													.font(.system(size: 11))
													.foregroundStyle(SBTheme.mutedText(colorScheme))
											}
										}
									}
									Spacer()
									if let ppg = player.pointsPerGame {
										VStack(alignment: .trailing, spacing: 2) {
											Text("\(ppg.oneDecimal) PPG")
												.font(.system(size: 12, weight: .bold, design: .monospaced))
											Text("\((player.reboundsPerGame ?? 0).oneDecimal)R · \((player.assistsPerGame ?? 0).oneDecimal)A")
												.font(.system(size: 11, design: .monospaced))
												.foregroundStyle(SBTheme.mutedText(colorScheme))
										}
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
			}
		} else {
			ProgressView("Loading roster…")
				.tint(SBTheme.accent)
				.padding(.top, 24)
		}
	}

	// MARK: - Injuries

	@ViewBuilder
	private var injuriesSection: some View {
		if let injuries {
			if injuries.players.isEmpty {
				ContentUnavailableView(
					"No Injuries Reported",
					systemImage: "cross.case",
					description: Text(injuries.updatedAt == nil ? "Injury report is not available yet." : "All players are currently off the injury report.")
				)
				.padding(.top, 24)
			} else {
				SportsballCard {
					VStack(spacing: 0) {
						ForEach(Array(injuries.players.enumerated()), id: \.element.id) { index, item in
							if index > 0 {
								Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
							}
							let row = VStack(alignment: .leading, spacing: 5) {
								HStack {
									Text(item.name)
										.font(.system(size: 13, weight: .semibold))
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
								}
							}
							.padding(12)

							if let pid = item.espnPlayerId, !pid.isEmpty {
								NavigationLink(value: PlayerRoute(league: league, espnPlayerId: pid, season: season)) {
									row
								}
								.buttonStyle(.plain)
							} else {
								row
							}
						}
					}
				}
				.padding(.horizontal, 14)
			}
		} else {
			ProgressView("Loading injury report…")
				.tint(SBTheme.accent)
				.padding(.top, 24)
		}
	}

	// MARK: - Subscriptions

	private func subscribeTeam() async {
		team = nil
		notFound = false
		let queryName = "\(league.convexPrefix)/queries:getTeam"
		let stream = session.client
			.subscribe(
				to: queryName,
				with: ["espnTeamId": espnTeamId, "season": season],
				yielding: TeamDoc?.self
			)
			.values

		do {
			for try await value in stream {
				if Task.isCancelled { break }
				if let value {
					team = value
					notFound = false
				} else {
					notFound = true
				}
			}
		} catch {}
	}

	private func subscribeSchedule(teamDocId: String) async {
		let queryName = "\(league.convexPrefix)/queries:getTeamSchedule"
		let stream = session.client
			.subscribe(
				to: queryName,
				with: ["teamId": teamDocId],
				yielding: [TeamScheduleGame].self
			)
			.values

		do {
			for try await value in stream {
				if Task.isCancelled { break }
				schedule = value
			}
		} catch {}
	}

	private func subscribeRoster(teamDocId: String) async {
		let queryName = "\(league.convexPrefix)/queries:getTeamRoster"
		let stream = session.client
			.subscribe(
				to: queryName,
				with: ["teamId": teamDocId],
				yielding: [PlayerDoc].self
			)
			.values

		do {
			for try await value in stream {
				if Task.isCancelled { break }
				roster = value
			}
		} catch {}
	}

	private func subscribeInjuries() async {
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
				injuries = value
			}
		} catch {}
	}
}
