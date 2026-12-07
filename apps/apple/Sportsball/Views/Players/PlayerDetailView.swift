import ConvexMobile
import SwiftUI

struct PlayerDetailView: View {
	@EnvironmentObject private var session: AppSession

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
					VStack(spacing: 16) {
						playerHeader(details.player)

						if let currentInjury = details.injuryReport?.injury {
							injuryBanner(currentInjury)
						}

						Picker("Section", selection: $selectedTab) {
							ForEach(TabSection.allCases) { tab in
								Text(tab.rawValue).tag(tab)
							}
						}
						.pickerStyle(.segmented)
						.padding(.horizontal, 16)

						switch selectedTab {
						case .overview:
							overviewSection(details.player)
						case .games:
							gamesSection
						case .teammates:
							teammatesSection(details.teammates)
						}
					}
					.padding(.vertical, 12)
				}
				.background(Color(.systemGroupedBackground))
			} else if notFound {
				ContentUnavailableView(
					"Player Not Found",
					systemImage: "person.slash",
					description: Text("No \(season) profile found for this player.")
				)
			} else {
				ProgressView("Loading player…")
					.frame(maxWidth: .infinity, maxHeight: .infinity)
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
		return VStack(spacing: 14) {
			HStack(spacing: 14) {
				PlayerHeadshotView(
					espnPlayerId: player.id,
					name: player.name,
					fallbackURL: player.headshot,
					size: 72
				)

				VStack(alignment: .leading, spacing: 5) {
					Text(player.name)
						.font(.title3.weight(.bold))

					HStack(spacing: 8) {
						if let teamEntry {
							NavigationLink(value: TeamRoute(league: league, espnTeamId: teamEntry.espnTeamId, season: season)) {
								HStack(spacing: 5) {
									TeamLogoView(league: league, abbreviation: player.team, espnTeamId: teamEntry.espnTeamId, size: 20)
									Text(teamEntry.fullName)
										.font(.subheadline.weight(.semibold))
								}
							}
							.buttonStyle(.plain)
						} else {
							Text(player.team)
								.font(.subheadline.weight(.semibold))
						}

						if !player.position.isEmpty {
							Text("• \(player.position)")
								.font(.subheadline)
								.foregroundStyle(.secondary)
						}
					}

					Text(bioSummary(player.bio))
						.font(.caption)
						.foregroundStyle(.secondary)
						.lineLimit(2)
				}
				Spacer()
			}
		}
		.padding(16)
		.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
		.padding(.horizontal, 16)
	}

	private func bioSummary(_ bio: PlayerBio) -> String {
		var parts: [String] = []
		if let height = bio.height, height != "Unknown", !height.isEmpty { parts.append(height) }
		if let weight = bio.weight, weight != "Unknown", !weight.isEmpty { parts.append(weight) }
		if let age = bio.age { parts.append("Age \(age.intValue)") }
		if let college = bio.college, college != "Unknown", !college.isEmpty { parts.append(college) }
		if let draft = bio.draft {
			parts.append("\(draft.year.intValue) R\(draft.round.intValue) Pick \(draft.pick.intValue)")
		}
		return parts.joined(separator: " • ")
	}

	private func injuryBanner(_ injury: PlayerCurrentInjury) -> some View {
		VStack(alignment: .leading, spacing: 6) {
			HStack {
				Label("Injury Report", systemImage: "cross.case.fill")
					.font(.caption.weight(.bold))
					.foregroundStyle(.red)
				Spacer()
				InjuryStatusBadge(status: injury.status)
			}
			if let text = injury.shortComment ?? injury.description, !text.isEmpty {
				Text(text)
					.font(.caption)
					.foregroundStyle(.secondary)
			}
		}
		.padding(14)
		.background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
		.overlay(
			RoundedRectangle(cornerRadius: 14, style: .continuous)
				.stroke(Color.red.opacity(0.25), lineWidth: 1)
		)
		.padding(.horizontal, 16)
	}

	// MARK: - Overview

	private func overviewSection(_ player: PlayerProfilePayload) -> some View {
		let stats = player.basicStats
		let shooting = player.shooting
		let calc = player.calculatedStats

		return VStack(spacing: 14) {
			LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
				statTile(label: "PPG", value: stats.points.oneDecimal)
				statTile(label: "RPG", value: stats.rebounds.oneDecimal)
				statTile(label: "APG", value: stats.assists.oneDecimal)
				statTile(label: "SPG", value: stats.steals.oneDecimal)
				statTile(label: "BPG", value: stats.blocks.oneDecimal)
				statTile(label: "MPG", value: stats.minutes.oneDecimal)
			}
			.padding(.horizontal, 16)

			VStack(alignment: .leading, spacing: 0) {
				Text("Shooting & Efficiency")
					.font(.caption.weight(.semibold))
					.foregroundStyle(.secondary)
					.textCase(.uppercase)
					.padding(.horizontal, 14)
					.padding(.vertical, 10)

				statListRow("Field Goal %", shooting.fieldGoalPct.pctString)
				statListRow("3-Point %", shooting.threePointPct.pctString)
				statListRow("Free Throw %", shooting.freeThrowPct.pctString)
				statListRow("Effective FG%", shooting.effectiveFgPct.pctString)
				statListRow("True Shooting %", calc.trueShootingPct.pctString)
				statListRow("Efficiency (EFF)", calc.efficiency.oneDecimal)
				statListRow("AST / TO Ratio", calc.assistToTurnover.oneDecimal)
				statListRow("Games Played", "\(stats.games.intValue)")
			}
			.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
			.padding(.horizontal, 16)

			if let gamesResponse {
				availabilityCard(gamesResponse)
			}
		}
	}

	private func statTile(label: String, value: String) -> some View {
		VStack(spacing: 4) {
			Text(value)
				.font(.title3.weight(.bold))
				.monospacedDigit()
			Text(label)
				.font(.caption2.weight(.semibold))
				.foregroundStyle(.secondary)
		}
		.frame(maxWidth: .infinity)
		.padding(.vertical, 12)
		.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
	}

	private func statListRow(_ title: String, _ value: String) -> some View {
		VStack(spacing: 0) {
			Divider().padding(.leading, 14)
			HStack {
				Text(title)
					.font(.subheadline)
				Spacer()
				Text(value)
					.font(.subheadline.weight(.semibold))
					.monospacedDigit()
			}
			.padding(.horizontal, 14)
			.padding(.vertical, 10)
		}
	}

	private func availabilityCard(_ response: PlayerGamesResponse) -> some View {
		VStack(alignment: .leading, spacing: 10) {
			Text("Availability")
				.font(.caption.weight(.semibold))
				.foregroundStyle(.secondary)
				.textCase(.uppercase)

			HStack(spacing: 12) {
				VStack(alignment: .leading, spacing: 2) {
					Text(response.availability.map { $0.pctString } ?? "—")
						.font(.title3.weight(.bold))
						.monospacedDigit()
					Text("Played")
						.font(.caption2)
						.foregroundStyle(.secondary)
				}
				Spacer()
				VStack(alignment: .trailing, spacing: 2) {
					Text("\(response.played.intValue) GP • \(response.started.intValue) GS • \(response.missed.intValue) Missed")
						.font(.caption.weight(.semibold))
						.monospacedDigit()
					if response.missedToInjury > 0 {
						Text("\(response.missedToInjury.intValue) missed due to injury")
							.font(.caption2)
							.foregroundStyle(.secondary)
					}
				}
			}

			if !response.injuries.isEmpty {
				Divider()
				Text("Injury History")
					.font(.caption2.weight(.semibold))
					.foregroundStyle(.secondary)
				ForEach(response.injuries) { item in
					HStack {
						VStack(alignment: .leading, spacing: 2) {
							Text(item.label)
								.font(.caption.weight(.semibold))
							Text("\(GameDay.formatYYYYMMDD(item.startDate)) – \(item.ongoing ? "Present" : GameDay.formatYYYYMMDD(item.endDate))")
								.font(.caption2)
								.foregroundStyle(.secondary)
						}
						Spacer()
						Text("\(item.games.intValue)g")
							.font(.caption.weight(.semibold))
							.foregroundStyle(.secondary)
							.monospacedDigit()
					}
				}
			}
		}
		.padding(14)
		.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
		.padding(.horizontal, 16)
	}

	// MARK: - Game Log

	@ViewBuilder
	private var gamesSection: some View {
		VStack(spacing: 12) {
			Toggle("Include missed games", isOn: $showMissedGames)
				.font(.subheadline)
				.padding(.horizontal, 16)

			if let gamesResponse {
				if gamesResponse.rows.isEmpty {
					ContentUnavailableView(
						"No Games Yet",
						systemImage: "sportscourt",
						description: Text("No game logs found for this season.")
					)
					.padding(.top, 24)
				} else {
					VStack(spacing: 0) {
						ForEach(Array(gamesResponse.rows.enumerated()), id: \.element.id) { idx, row in
							if idx > 0 {
								Divider().padding(.leading, 14)
							}
							NavigationLink(value: GameRoute(league: league, espnGameId: row.espnGameId)) {
								gameLogRow(row)
							}
							.buttonStyle(.plain)
						}
					}
					.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
					.padding(.horizontal, 16)
				}
			} else {
				ProgressView("Loading game log…")
					.padding(.top, 24)
			}
		}
	}

	private func gameLogRow(_ row: PlayerGameRow) -> some View {
		VStack(alignment: .leading, spacing: 6) {
			HStack {
				Text(GameDay.formatYYYYMMDD(row.gameDate))
					.font(.caption.weight(.semibold))
					.foregroundStyle(.secondary)
				Text("\(row.isHome ? "vs" : "@") \(row.opponent)")
					.font(.subheadline.weight(.semibold))
				Spacer()
				HStack(spacing: 4) {
					Text(row.won ? "W" : "L")
						.font(.caption.weight(.bold))
						.foregroundStyle(row.won ? .green : .red)
					Text("\(row.teamScore.intValue)-\(row.oppScore.intValue)")
						.font(.caption.weight(.semibold))
						.foregroundStyle(.secondary)
						.monospacedDigit()
				}
			}

			if let reason = row.missedReason {
				Text("Did not play — \(reason)")
					.font(.caption)
					.foregroundStyle(.orange)
			} else {
				HStack(spacing: 12) {
					Text("\(row.pts.intValue) PTS")
						.font(.caption.weight(.bold))
					Text("\(row.reb.intValue) REB")
						.font(.caption)
						.foregroundStyle(.secondary)
					Text("\(row.ast.intValue) AST")
						.font(.caption)
						.foregroundStyle(.secondary)
					Spacer()
					Text("\(row.fgm.intValue)/\(row.fga.intValue) FG • \(row.min.intValue)m")
						.font(.caption2)
						.foregroundStyle(.tertiary)
				}
				.monospacedDigit()
			}
		}
		.padding(.horizontal, 14)
		.padding(.vertical, 10)
	}

	// MARK: - Teammates

	private func teammatesSection(_ teammates: [PlayerProfilePayload]) -> some View {
		let sorted = teammates.sorted { $0.basicStats.points > $1.basicStats.points }
		return Group {
			if sorted.isEmpty {
				ContentUnavailableView(
					"No Teammates Listed",
					systemImage: "person.2"
				)
				.padding(.top, 24)
			} else {
				VStack(spacing: 0) {
					ForEach(Array(sorted.enumerated()), id: \.element.id) { idx, mate in
						if idx > 0 {
							Divider().padding(.leading, 66)
						}
						NavigationLink(value: PlayerRoute(league: league, espnPlayerId: mate.id, season: season)) {
							HStack(spacing: 12) {
								PlayerHeadshotView(espnPlayerId: mate.id, name: mate.name, fallbackURL: mate.headshot, size: 40)
								VStack(alignment: .leading, spacing: 2) {
									Text(mate.name)
										.font(.subheadline.weight(.semibold))
									if !mate.position.isEmpty {
										Text(mate.position)
											.font(.caption)
											.foregroundStyle(.secondary)
									}
								}
								Spacer()
								Text("\(mate.basicStats.points.oneDecimal) PPG")
									.font(.caption.weight(.semibold))
									.foregroundStyle(.secondary)
									.monospacedDigit()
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
