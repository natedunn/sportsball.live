import ConvexMobile
import SwiftUI

struct ExploreView: View {
	@EnvironmentObject private var session: AppSession
	@Environment(\.colorScheme) private var colorScheme

	@State private var query = ""
	@State private var playerResults: [PlayerSearchResult] = []
	@State private var searching = false

	private var season: String { session.currentSeason(for: session.league) }
	private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

	private var matchingTeams: [TeamBrandEntry] {
		let all = TeamDirectory.entries(for: session.league).sorted { $0.fullName < $1.fullName }
		guard !trimmedQuery.isEmpty else { return all }
		let lower = trimmedQuery.lowercased()
		return all.filter {
			$0.fullName.lowercased().contains(lower) || $0.abbreviation.lowercased().contains(lower)
		}
	}

	var body: some View {
		NavigationStack {
			ScrollView {
				VStack(spacing: 14) {
					if !trimmedQuery.isEmpty {
						SportsballCard {
							VStack(spacing: 0) {
								SBSectionBand(title: "Players", topBorder: false)
								if searching && playerResults.isEmpty {
									HStack(spacing: 10) {
										ProgressView().tint(SBTheme.accent)
										Text("Searching players…")
											.font(.system(size: 13))
											.foregroundStyle(SBTheme.mutedText(colorScheme))
									}
									.padding(14)
								} else if playerResults.isEmpty {
									Text("No matching \(session.league.displayName) players")
										.font(.system(size: 13))
										.foregroundStyle(SBTheme.mutedText(colorScheme))
										.padding(14)
								} else {
									ForEach(Array(playerResults.enumerated()), id: \.element.id) { idx, player in
										if idx > 0 {
											Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
										}
										NavigationLink(value: PlayerRoute(league: session.league, espnPlayerId: player.id, season: season)) {
											HStack(spacing: 12) {
												PlayerHeadshotView(espnPlayerId: player.id, name: player.name, size: 36)
												VStack(alignment: .leading, spacing: 2) {
													Text(player.name)
														.font(.system(size: 14, weight: .semibold))
													HStack(spacing: 6) {
														Text(player.team)
															.font(.system(size: 11, weight: .semibold, design: .monospaced))
															.foregroundStyle(SBTheme.mutedText(colorScheme))
														if !player.position.isEmpty {
															Text("· \(player.position)")
																.font(.system(size: 11, design: .monospaced))
																.foregroundStyle(SBTheme.mutedText(colorScheme))
														}
													}
												}
												Spacer()
												Image(systemName: "chevron.right")
													.font(.caption)
													.foregroundStyle(SBTheme.mutedText(colorScheme))
											}
											.padding(.horizontal, 12)
											.padding(.vertical, 10)
										}
										.buttonStyle(.plain)
									}
								}
							}
						}
					}

					SportsballCard {
						VStack(spacing: 0) {
							SBSectionBand(
								title: trimmedQuery.isEmpty ? "\(session.league.displayName) Teams" : "Teams",
								topBorder: false
							)
							if matchingTeams.isEmpty {
								Text("No matching teams")
									.font(.system(size: 13))
									.foregroundStyle(SBTheme.mutedText(colorScheme))
									.padding(14)
							} else {
								ForEach(Array(matchingTeams.enumerated()), id: \.element.espnTeamId) { idx, team in
									if idx > 0 {
										Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
									}
									NavigationLink(value: TeamRoute(league: session.league, espnTeamId: team.espnTeamId, season: season)) {
										HStack(spacing: 12) {
											TeamLogoView(
												league: session.league,
												abbreviation: team.abbreviation,
												espnTeamId: team.espnTeamId,
												slug: team.logoSlug,
												size: 26
											)
											Text(team.abbreviation)
												.font(.system(size: 12, weight: .bold, design: .monospaced))
												.foregroundStyle(SBTheme.mutedText(colorScheme))
												.frame(width: 34, alignment: .leading)
											Text(team.fullName)
												.font(.system(size: 14, weight: .medium))
												.lineLimit(1)
											Spacer()
											if session.isFavorite(league: session.league, teamId: team.espnTeamId) {
												Image(systemName: "star.fill")
													.font(.caption)
													.foregroundStyle(SBTheme.accent)
											}
										}
										.padding(.horizontal, 12)
										.padding(.vertical, 10)
									}
									.buttonStyle(.plain)
								}
							}
						}
					}
				}
				.padding(14)
			}
			.background(SBTheme.background(colorScheme))
			.navigationTitle("Explore")
			.navigationBarTitleDisplayMode(.inline)
			.searchable(text: $query, prompt: "Search \(session.league.displayName) players or teams")
			.toolbar {
				ToolbarItem(placement: .topBarTrailing) {
					LeaguePickerMenu()
				}
			}
			.sportsballNavigationDestinations()
			.task(id: "\(session.serverURL)|\(session.league.rawValue)|\(season)|\(trimmedQuery)") {
				await searchPlayers()
			}
		}
	}

	private func searchPlayers() async {
		guard trimmedQuery.count >= 2 else {
			playerResults = []
			searching = false
			return
		}
		searching = true
		try? await Task.sleep(for: .milliseconds(200))
		guard !Task.isCancelled else { return }

		let queryName = "\(session.league.convexPrefix)/queries:searchPlayers"
		let stream = session.client
			.subscribe(
				to: queryName,
				with: ["season": season, "term": trimmedQuery],
				yielding: [PlayerSearchResult].self
			)
			.values

		do {
			for try await value in stream {
				if Task.isCancelled { break }
				playerResults = value
				searching = false
			}
		} catch {
			searching = false
		}
	}
}
