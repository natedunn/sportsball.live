import ConvexMobile
import SwiftUI

struct PlayerDetailView: View {
	@EnvironmentObject private var session: AppSession
	@Environment(\.colorScheme) private var colorScheme

	let league: League
	let espnPlayerId: String
	let seasonOverride: String?

	enum TabSection: String, CaseIterable, Identifiable {
		case overview = "Overview"
		case games = "Games"
		case teammates = "Teammates"
		var id: String { rawValue }
	}

	@State private var details: PlayerDetailsResponse?
	@State private var notFound = false
	@State private var gamesResponse: PlayerGamesResponse?
	@State private var selectedTab: TabSection = .overview
	@State private var showMissedGames = false

	private var season: String {
		seasonOverride ?? session.currentSeason(for: league)
	}

	var body: some View {
		Group {
			if let details {
				ScrollView {
					VStack(spacing: 0) {
						playerHeader(details.player)

						VStack(spacing: 14) {
							if let currentInjury = details.injuryReport?.injury {
								injuryBanner(currentInjury)
							}

							SBSegmentedBar(options: TabSection.allCases, selection: $selectedTab)
								.padding(.horizontal, 14)

							switch selectedTab {
							case .overview:
								overviewSection(details.player)
							case .games:
								gamesSection
							case .teammates:
								teammatesSection(details.teammates)
							}
						}
						.padding(.vertical, 14)
					}
				}
				.background(SBTheme.background(colorScheme))
			} else if notFound {
				ContentUnavailableView(
					"Player Not Found",
					systemImage: "person.slash",
					description: Text("No \(season) profile found for this player.")
				)
				.background(SBTheme.background(colorScheme))
			} else {
				ProgressView("Loading player…")
					.tint(SBTheme.accent)
					.frame(maxWidth: .infinity, maxHeight: .infinity)
					.background(SBTheme.background(colorScheme))
			}
		}
		.navigationTitle(details?.player.name ?? "Player")
		.navigationBarTitleDisplayMode(.inline)
		.task(id: "\(session.serverURL)|\(league.rawValue)|\(espnPlayerId)|\(season)") {
			await subscribePlayerDetails()
		}
		.task(id: "\(session.serverURL)|\(league.rawValue)|\(espnPlayerId)|\(season)|games|\(showMissedGames)") {
			await subscribePlayerGames()
		}
	}

	// MARK: - Header

	private func playerHeader(_ player: PlayerProfilePayload) -> some View {
		let teamEntry = TeamDirectory.entry(league: league, abbreviation: player.team)
		let teamColor = TeamDirectory.color(league: league, abbreviation: player.team, espnTeamId: teamEntry?.espnTeamId, colorScheme: colorScheme)

		return ZStack {
			TeamFlickeringGrid(color: teamColor, fade: .bottom, maxOpacity: 0.5)

			HStack(spacing: 14) {
				PlayerHeadshotView(
					espnPlayerId: player.id,
					name: player.name,
					fallbackURL: player.headshot,
					size: 72
				)

				VStack(alignment: .leading, spacing: 5) {
					Text(player.name)
						.font(.system(size: 20, weight: .bold))

					HStack(spacing: 7) {
						if let teamEntry {
							NavigationLink(value: TeamRoute(league: league, espnTeamId: teamEntry.espnTeamId, season: season)) {
								HStack(spacing: 5) {
									TeamLogoView(league: league, abbreviation: player.team, espnTeamId: teamEntry.espnTeamId, size: 19)
									Text(teamEntry.fullName)
										.font(.system(size: 13, weight: .semibold))
								}
							}
							.buttonStyle(.plain)
						} else {
							Text(player.team)
								.font(.system(size: 13, weight: .semibold, design: .monospaced))
						}

						if !player.position.isEmpty {
							Text("· \(player.position)")
								.font(.system(size: 12, design: .monospaced))
								.foregroundStyle(SBTheme.mutedText(colorScheme))
						}
					}

					Text(bioSummary(player.bio))
						.font(.system(size: 11, design: .monospaced))
						.foregroundStyle(SBTheme.mutedText(colorScheme))
						.lineLimit(2)
				}
				Spacer()
			}
			.padding(16)
		}
		.frame(maxWidth: .infinity)
		.background(SBTheme.card(colorScheme))
		.overlay(alignment: .bottom) {
			Rectangle().fill(SBTheme.border(colorScheme)).frame(height: 1)
		}
	}

	private func bioSummary(_ bio: PlayerBio) -> String {
		var parts: [String] = []
		if let height = bio.height, height != "Unknown", !height.isEmpty { parts.append(height) }
		if let weight = bio.weight, weight != "Unknown", !weight.isEmpty { parts.append(weight) }
		if let age = bio.age { parts.append("Age \(age.intValue)") }
		if let college = bio.college, college != "Unknown", !college.isEmpty { parts.append(college) }
		if let draft = bio.draft {
			parts.append("\(draft.year.intValue) R\(draft.round.intValue) #\(draft.pick.intValue)")
		}
		return parts.joined(separator: " · ")
	}

	private func injuryBanner(_ injury: PlayerCurrentInjury) -> some View {
		VStack(alignment: .leading, spacing: 6) {
			HStack {
				Label("INJURY REPORT", systemImage: "cross.case.fill")
					.font(.system(size: 11, weight: .bold, design: .monospaced))
					.foregroundStyle(.red)
				Spacer()
				InjuryStatusBadge(status: injury.status)
			}
			if let text = injury.shortComment ?? injury.description, !text.isEmpty {
				Text(text)
					.font(.system(size: 12))
					.foregroundStyle(SBTheme.mutedText(colorScheme))
			}
		}
		.padding(12)
		.background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
		.overlay(
			RoundedRectangle(cornerRadius: 9, style: .continuous)
				.stroke(Color.red.opacity(0.3), lineWidth: 1)
		)
		.padding(.horizontal, 14)
	}

	// MARK: - Overview

	private func overviewSection(_ player: PlayerProfilePayload) -> some View {
		let stats = player.basicStats
		let shooting = player.shooting
		let calc = player.calculatedStats

		return VStack(spacing: 14) {
			LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
				statTile(label: "PPG", value: stats.points.oneDecimal)
				statTile(label: "RPG", value: stats.rebounds.oneDecimal)
				statTile(label: "APG", value: stats.assists.oneDecimal)
				statTile(label: "SPG", value: stats.steals.oneDecimal)
				statTile(label: "BPG", value: stats.blocks.oneDecimal)
				statTile(label: "MPG", value: stats.minutes.oneDecimal)
			}
			.padding(.horizontal, 14)

			SportsballCard {
				VStack(spacing: 0) {
					SBSectionBand(title: "Shooting & Efficiency", topBorder: false)
					statListRow("Field Goal %", shooting.fieldGoalPct.pctString, first: true)
					statListRow("3-Point %", shooting.threePointPct.pctString)
					statListRow("Free Throw %", shooting.freeThrowPct.pctString)
					statListRow("Effective FG%", shooting.effectiveFgPct.pctString)
					statListRow("True Shooting %", calc.trueShootingPct.pctString)
					statListRow("Efficiency (EFF)", calc.efficiency.oneDecimal)
					statListRow("AST / TO Ratio", calc.assistToTurnover.oneDecimal)
					statListRow("Games Played", "\(stats.games.intValue)")
				}
			}
			.padding(.horizontal, 14)

			if let gamesResponse {
				availabilityCard(gamesResponse)
			}
		}
	}

	private func statTile(label: String, value: String) -> some View {
		VStack(spacing: 3) {
			Text(value)
				.font(.system(size: 20, weight: .bold, design: .monospaced))
			Text(label)
				.font(.system(size: 10, weight: .semibold, design: .monospaced))
				.foregroundStyle(SBTheme.mutedText(colorScheme))
		}
		.frame(maxWidth: .infinity)
		.padding(.vertical, 12)
		.background(SBTheme.card(colorScheme), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
		.overlay(
			RoundedRectangle(cornerRadius: 9, style: .continuous)
				.stroke(SBTheme.border(colorScheme), lineWidth: 1)
		)
	}

	private func statListRow(_ title: String, _ value: String, first: Bool = false) -> some View {
		VStack(spacing: 0) {
			if !first {
				Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
			}
			HStack {
				Text(title)
					.font(.system(size: 13))
				Spacer()
				Text(value)
					.font(.system(size: 13, weight: .semibold, design: .monospaced))
			}
			.padding(.horizontal, 12)
			.padding(.vertical, 10)
		}
	}

	private func availabilityCard(_ response: PlayerGamesResponse) -> some View {
		SportsballCard {
			VStack(alignment: .leading, spacing: 0) {
				SBSectionBand(title: "Availability", topBorder: false)
				HStack(spacing: 12) {
					VStack(alignment: .leading, spacing: 2) {
						Text(response.availability.map { $0.pctString } ?? "—")
							.font(.system(size: 20, weight: .bold, design: .monospaced))
						Text("Played")
							.font(.system(size: 11))
							.foregroundStyle(SBTheme.mutedText(colorScheme))
					}
					Spacer()
					VStack(alignment: .trailing, spacing: 2) {
						Text("\(response.played.intValue) GP · \(response.started.intValue) GS · \(response.missed.intValue) Missed")
							.font(.system(size: 12, weight: .semibold, design: .monospaced))
						if response.missedToInjury > 0 {
							Text("\(response.missedToInjury.intValue) missed due to injury")
								.font(.system(size: 11))
								.foregroundStyle(SBTheme.mutedText(colorScheme))
						}
					}
				}
				.padding(12)

				if !response.injuries.isEmpty {
					SBSectionBand(title: "Injury History")
					ForEach(Array(response.injuries.enumerated()), id: \.element.id) { idx, item in
						if idx > 0 {
							Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
						}
						HStack {
							VStack(alignment: .leading, spacing: 2) {
								Text(item.label)
									.font(.system(size: 13, weight: .semibold))
								Text("\(GameDay.formatYYYYMMDD(item.startDate)) – \(item.ongoing ? "Present" : GameDay.formatYYYYMMDD(item.endDate))")
									.font(.system(size: 11, design: .monospaced))
									.foregroundStyle(SBTheme.mutedText(colorScheme))
							}
							Spacer()
							Text("\(item.games.intValue)g")
								.font(.system(size: 12, weight: .semibold, design: .monospaced))
								.foregroundStyle(SBTheme.mutedText(colorScheme))
						}
						.padding(.horizontal, 12)
						.padding(.vertical, 9)
					}
				}
			}
		}
		.padding(.horizontal, 14)
	}

	// MARK: - Game Log

	@ViewBuilder
	private var gamesSection: some View {
		VStack(spacing: 12) {
			Toggle("Include missed games", isOn: $showMissedGames)
				.font(.system(size: 13, weight: .medium))
				.tint(SBTheme.accent)
				.padding(.horizontal, 14)

			if let gamesResponse {
				if gamesResponse.rows.isEmpty {
					ContentUnavailableView(
						"No Games Yet",
						systemImage: "sportscourt",
						description: Text("No game logs found for this season.")
					)
					.padding(.top, 24)
				} else {
					SportsballCard {
						VStack(spacing: 0) {
							ForEach(Array(gamesResponse.rows.enumerated()), id: \.element.id) { idx, row in
								if idx > 0 {
									Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
								}
								NavigationLink(value: GameRoute(league: league, espnGameId: row.espnGameId)) {
									gameLogRow(row)
								}
								.buttonStyle(.plain)
							}
						}
					}
					.padding(.horizontal, 14)
				}
			} else {
				ProgressView("Loading game log…")
					.tint(SBTheme.accent)
					.padding(.top, 24)
			}
		}
	}

	private func gameLogRow(_ row: PlayerGameRow) -> some View {
		VStack(alignment: .leading, spacing: 6) {
			HStack {
				Text(GameDay.formatYYYYMMDD(row.gameDate))
					.font(.system(size: 11, weight: .semibold, design: .monospaced))
					.foregroundStyle(SBTheme.mutedText(colorScheme))
				Text("\(row.isHome ? "vs" : "@") \(row.opponent)")
					.font(.system(size: 13, weight: .bold))
				Spacer()
				HStack(spacing: 4) {
					Text(row.won ? "W" : "L")
						.font(.system(size: 11, weight: .bold, design: .monospaced))
						.foregroundStyle(row.won ? .green : .red)
					Text("\(row.teamScore.intValue)-\(row.oppScore.intValue)")
						.font(.system(size: 12, weight: .semibold, design: .monospaced))
						.foregroundStyle(SBTheme.mutedText(colorScheme))
				}
			}

			if let reason = row.missedReason {
				Text("Did not play — \(reason)")
					.font(.system(size: 12))
					.foregroundStyle(.orange)
			} else {
				HStack(spacing: 12) {
					Text("\(row.pts.intValue) PTS")
						.font(.system(size: 12, weight: .bold, design: .monospaced))
					Text("\(row.reb.intValue) REB")
						.font(.system(size: 12, design: .monospaced))
						.foregroundStyle(SBTheme.mutedText(colorScheme))
					Text("\(row.ast.intValue) AST")
						.font(.system(size: 12, design: .monospaced))
						.foregroundStyle(SBTheme.mutedText(colorScheme))
					Spacer()
					Text("\(row.fgm.intValue)/\(row.fga.intValue) FG · \(row.min.intValue)m")
						.font(.system(size: 11, design: .monospaced))
						.foregroundStyle(SBTheme.mutedText(colorScheme))
				}
			}
		}
		.padding(.horizontal, 12)
		.padding(.vertical, 10)
	}

	// MARK: - Teammates

	private func teammatesSection(_ teammates: [PlayerProfilePayload]) -> some View {
		let sorted = teammates.sorted { $0.basicStats.points > $1.basicStats.points }
		return Group {
			if sorted.isEmpty {
				ContentUnavailableView("No Teammates Listed", systemImage: "person.2")
					.padding(.top, 24)
			} else {
				SportsballCard {
					VStack(spacing: 0) {
						ForEach(Array(sorted.enumerated()), id: \.element.id) { idx, mate in
							if idx > 0 {
								Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
							}
							NavigationLink(value: PlayerRoute(league: league, espnPlayerId: mate.id, season: season)) {
								HStack(spacing: 12) {
									PlayerHeadshotView(espnPlayerId: mate.id, name: mate.name, fallbackURL: mate.headshot, size: 38)
									VStack(alignment: .leading, spacing: 2) {
										Text(mate.name)
											.font(.system(size: 14, weight: .semibold))
										if !mate.position.isEmpty {
											Text(mate.position)
												.font(.system(size: 11, design: .monospaced))
												.foregroundStyle(SBTheme.mutedText(colorScheme))
										}
									}
									Spacer()
									Text("\(mate.basicStats.points.oneDecimal) PPG")
										.font(.system(size: 12, weight: .semibold, design: .monospaced))
										.foregroundStyle(SBTheme.mutedText(colorScheme))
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
		}
	}

	// MARK: - Subscriptions

	private func subscribePlayerDetails() async {
		details = nil
		notFound = false
		let queryName = "\(league.convexPrefix)/queries:getPlayerDetails"
		let stream = session.client
			.subscribe(
				to: queryName,
				with: ["season": season, "espnPlayerId": espnPlayerId],
				yielding: PlayerDetailsResponse?.self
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

	private func subscribePlayerGames() async {
		let queryName = "\(league.convexPrefix)/queries:getPlayerGames"
		let stream = session.client
			.subscribe(
				to: queryName,
				with: [
					"season": season,
					"espnPlayerId": espnPlayerId,
					"show": showMissedGames ? "all" : "played",
					"pageSize": 30,
				],
				yielding: PlayerGamesResponse?.self
			)
			.values

		do {
			for try await value in stream {
				if Task.isCancelled { break }
				gamesResponse = value
			}
		} catch {}
	}
}
