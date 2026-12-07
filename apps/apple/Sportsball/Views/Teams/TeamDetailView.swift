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
					VStack(spacing: 16) {
						heroBanner(team)

						Picker("Section", selection: $selectedTab) {
							ForEach(TabSection.allCases) { tab in
								Text(tab.rawValue).tag(tab)
							}
						}
						.pickerStyle(.segmented)
						.padding(.horizontal, 16)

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
					.padding(.vertical, 12)
				}
				.background(Color(.systemGroupedBackground))
			} else if notFound {
				ContentUnavailableView(
					"Team Not Found",
					systemImage: "shield",
					description: Text("No \(season) data found for this team.")
				)
			} else {
				ProgressView("Loading team…")
					.frame(maxWidth: .infinity, maxHeight: .infinity)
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
						.foregroundStyle(isFavorite ? Color.yellow : Color.primary)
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
		return VStack(spacing: 14) {
			HStack(spacing: 14) {
				TeamLogoView(league: league, team: team, size: 60)

				VStack(alignment: .leading, spacing: 4) {
					Text(team.fullName)
						.font(.title3.weight(.bold))
						.lineLimit(2)

					HStack(spacing: 8) {
						Text(team.recordString)
							.font(.headline.weight(.semibold))
							.monospacedDigit()
						if let rank = team.conferenceRank, let conf = team.conference, !conf.isEmpty {
							Text("• #\(rank.intValue) \(conf.replacingOccurrences(of: " Conference", with: ""))")
								.font(.subheadline)
								.foregroundStyle(.secondary)
						}
					}
				}
				Spacer()
			}

			HStack(spacing: 8) {
				if let home = team.homeRecord, !home.isEmpty {
					recordChip(label: "Home", value: home)
				}
				if let away = team.awayRecord, !away.isEmpty {
					recordChip(label: "Away", value: away)
				}
				if let l10 = team.last10, !l10.isEmpty {
					recordChip(label: "L10", value: l10)
				}
				if let streak = team.streak, !streak.isEmpty {
					recordChip(label: "Streak", value: streak)
				}
			}
		}
		.padding(16)
		.background(
			RoundedRectangle(cornerRadius: 18, style: .continuous)
				.fill(Color(.secondarySystemGroupedBackground))
				.overlay(
					RoundedRectangle(cornerRadius: 18, style: .continuous)
						.fill(accent.opacity(0.08))
				)
		)
		.overlay(
			RoundedRectangle(cornerRadius: 18, style: .continuous)
				.stroke(accent.opacity(0.22), lineWidth: 1)
		)
		.padding(.horizontal, 16)
	}

	private func recordChip(label: String, value: String) -> some View {
		VStack(spacing: 2) {
			Text(label)
				.font(.caption2)
				.foregroundStyle(.secondary)
			Text(value)
				.font(.caption.weight(.semibold))
				.monospacedDigit()
		}
		.frame(maxWidth: .infinity)
		.padding(.vertical, 6)
		.background(Color(.tertiarySystemGroupedBackground).opacity(0.8), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
	}

	// MARK: - Stats

	private func statsSection(_ team: TeamDoc) -> some View {
		let totalTeams = Int((team.rankedTeamCount ?? 30).rounded())
		return VStack(spacing: 14) {
			statGroup(title: "Scoring & Ratings", rows: [
				("Points / Game", team.pointsFor?.oneDecimal ?? "—", team.rankPpg),
				("Opp Points / Game", team.pointsAgainst?.oneDecimal ?? "—", team.rankOppPpg),
				("Point Margin", team.margin?.signedOneDecimal ?? "—", team.rankMargin),
				("Offensive Rating", team.offensiveRating?.oneDecimal ?? "—", team.rankOrtg),
				("Defensive Rating", team.defensiveRating?.oneDecimal ?? "—", team.rankDrtg),
				("Net Rating", team.netRating?.signedOneDecimal ?? "—", team.rankNetRtg),
				("Pace", team.pace?.oneDecimal ?? "—", team.rankPace),
			], totalTeams: totalTeams)

			statGroup(title: "Shooting", rows: [
				("Field Goal %", team.fgPct?.pctString ?? "—", team.rankFgPct),
				("3-Point %", team.threePct?.pctString ?? "—", team.rankThreePct),
				("Free Throw %", team.ftPct?.pctString ?? "—", team.rankFtPct),
				("Effective FG%", team.efgPct?.pctString ?? "—", team.rankEfgPct),
				("True Shooting %", team.tsPct?.pctString ?? "—", team.rankTsPct),
			], totalTeams: totalTeams)

			statGroup(title: "Playmaking & Defense", rows: [
				("Rebounds / Game", team.rpg?.oneDecimal ?? "—", team.rankRpg),
				("Assists / Game", team.apg?.oneDecimal ?? "—", team.rankApg),
				("Turnovers / Game", team.tovPg?.oneDecimal ?? "—", team.rankTov),
				("AST / TO Ratio", team.astToRatio?.oneDecimal ?? "—", team.rankAstToRatio),
				("Steals / Game", team.spg?.oneDecimal ?? "—", team.rankSpg),
				("Blocks / Game", team.bpg?.oneDecimal ?? "—", team.rankBpg),
			], totalTeams: totalTeams)
		}
		.padding(.horizontal, 16)
	}

	private func statGroup(title: String, rows: [(String, String, Double?)], totalTeams: Int) -> some View {
		VStack(alignment: .leading, spacing: 0) {
			Text(title)
				.font(.caption.weight(.semibold))
				.foregroundStyle(.secondary)
				.textCase(.uppercase)
				.padding(.horizontal, 14)
				.padding(.vertical, 10)

			ForEach(Array(rows.enumerated()), id: \.offset) { idx, row in
				Divider().padding(.leading, 14)
				HStack {
					Text(row.0)
						.font(.subheadline)
					Spacer()
					Text(row.1)
						.font(.subheadline.weight(.semibold))
						.monospacedDigit()
					if let rank = row.2 {
						StatRankPill(rank: rank.intValue, totalTeams: totalTeams)
							.frame(width: 44, alignment: .trailing)
					}
				}
				.padding(.horizontal, 14)
				.padding(.vertical, 10)
			}
		}
		.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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

				VStack(spacing: 14) {
					if !upcoming.isEmpty {
						scheduleListCard(title: "Upcoming", games: upcoming)
					}
					if !completed.isEmpty {
						scheduleListCard(title: "Results", games: completed)
					}
				}
				.padding(.horizontal, 16)
			}
		} else {
			ProgressView("Loading schedule…")
				.padding(.top, 24)
		}
	}

	private func scheduleListCard(title: String, games: [TeamScheduleGame]) -> some View {
		VStack(alignment: .leading, spacing: 0) {
			Text(title)
				.font(.caption.weight(.semibold))
				.foregroundStyle(.secondary)
				.textCase(.uppercase)
				.padding(.horizontal, 14)
				.padding(.vertical, 10)

			ForEach(games) { game in
				Divider().padding(.leading, 14)
				NavigationLink(value: GameRoute(league: league, espnGameId: game.espnGameId)) {
					HStack(spacing: 10) {
						Text(GameDay.shortDate(ms: game.scheduledStart))
							.font(.caption)
							.foregroundStyle(.secondary)
							.frame(width: 48, alignment: .leading)

						Text(game.isHome ? "vs" : "@")
							.font(.caption.weight(.semibold))
							.foregroundStyle(.tertiary)
							.frame(width: 18)

						TeamLogoView(league: league, team: game.opponent, size: 22)

						Text(game.opponent?.name ?? "TBD")
							.font(.subheadline.weight(.medium))
							.lineLimit(1)

						Spacer()

						if game.isCompleted, let ts = game.teamScore, let os = game.oppScore {
							let won = ts > os
							HStack(spacing: 5) {
								Text(won ? "W" : "L")
									.font(.caption.weight(.bold))
									.foregroundStyle(won ? .green : .red)
								Text("\(ts.intValue)-\(os.intValue)")
									.font(.subheadline.weight(.semibold))
									.monospacedDigit()
							}
						} else {
							GameStatusBadge(
								eventStatus: game.eventStatus,
								statusDetail: game.statusDetail,
								scheduledStart: game.scheduledStart
							)
						}
					}
					.padding(.horizontal, 14)
					.padding(.vertical, 10)
				}
				.buttonStyle(.plain)
			}
		}
		.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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
				VStack(spacing: 0) {
					ForEach(Array(sorted.enumerated()), id: \.element.id) { index, player in
						if index > 0 {
							Divider().padding(.leading, 68)
						}
						NavigationLink(value: PlayerRoute(league: league, espnPlayerId: player.espnPlayerId, season: season)) {
							HStack(spacing: 12) {
								PlayerHeadshotView(
									espnPlayerId: player.espnPlayerId,
									name: player.name,
									fallbackURL: player.headshot,
									size: 42
								)
								VStack(alignment: .leading, spacing: 2) {
									Text(player.name)
										.font(.subheadline.weight(.semibold))
										.lineLimit(1)
									HStack(spacing: 6) {
										if let jersey = player.jersey, !jersey.isEmpty {
											Text("#\(jersey)")
												.font(.caption)
												.foregroundStyle(.secondary)
										}
										if let pos = player.position, !pos.isEmpty {
											Text(pos)
												.font(.caption)
												.foregroundStyle(.secondary)
										}
										if let height = player.height, !height.isEmpty {
											Text("• \(height)")
												.font(.caption)
												.foregroundStyle(.tertiary)
										}
									}
								}
								Spacer()
								if let ppg = player.pointsPerGame {
									VStack(alignment: .trailing, spacing: 2) {
										Text("\(ppg.oneDecimal) PPG")
											.font(.caption.weight(.bold))
											.monospacedDigit()
										Text("\((player.reboundsPerGame ?? 0).oneDecimal) REB • \((player.assistsPerGame ?? 0).oneDecimal) AST")
											.font(.caption2)
											.foregroundStyle(.secondary)
											.monospacedDigit()
									}
								}
							}
							.padding(.horizontal, 14)
							.padding(.vertical, 10)
						}
						.buttonStyle(.plain)
					}
				}
				.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
				.padding(.horizontal, 16)
			}
		} else {
			ProgressView("Loading roster…")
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
				VStack(spacing: 0) {
					ForEach(Array(injuries.players.enumerated()), id: \.element.id) { index, item in
						if index > 0 {
							Divider().padding(.leading, 14)
						}
						let row = VStack(alignment: .leading, spacing: 5) {
							HStack {
								Text(item.name)
									.font(.subheadline.weight(.semibold))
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
							}
						}
						.padding(14)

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
				.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
				.padding(.horizontal, 16)
			}
		} else {
			ProgressView("Loading injury report…")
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
