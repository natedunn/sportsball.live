import ConvexMobile
import SwiftUI

struct ExploreView: View {
	@EnvironmentObject private var session: AppSession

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
			List {
				if !trimmedQuery.isEmpty {
					Section("Players") {
						if searching && playerResults.isEmpty {
							HStack(spacing: 10) {
								ProgressView()
								Text("Searching players…")
									.font(.subheadline)
									.foregroundStyle(.secondary)
							}
						} else if playerResults.isEmpty {
							Text("No matching \(session.league.displayName) players")
								.font(.subheadline)
								.foregroundStyle(.secondary)
						} else {
							ForEach(playerResults) { player in
								NavigationLink(value: PlayerRoute(league: session.league, espnPlayerId: player.id, season: season)) {
									HStack(spacing: 12) {
										PlayerHeadshotView(espnPlayerId: player.id, name: player.name, size: 36)
										VStack(alignment: .leading, spacing: 2) {
											Text(player.name)
												.font(.subheadline.weight(.semibold))
											HStack(spacing: 6) {
												Text(player.team)
													.font(.caption.weight(.medium))
													.foregroundStyle(.secondary)
												if !player.position.isEmpty {
													Text("• \(player.position)")
														.font(.caption)
														.foregroundStyle(.tertiary)
												}
											}
										}
									}
								}
							}
						}
					}
				}

				Section(trimmedQuery.isEmpty ? "\(session.league.displayName) Teams" : "Teams") {
					if matchingTeams.isEmpty {
						Text("No matching teams")
							.font(.subheadline)
							.foregroundStyle(.secondary)
					} else {
						ForEach(matchingTeams, id: \.espnTeamId) { team in
							NavigationLink(value: TeamRoute(league: session.league, espnTeamId: team.espnTeamId, season: season)) {
								HStack(spacing: 12) {
									TeamLogoView(
										league: session.league,
										abbreviation: team.abbreviation,
										espnTeamId: team.espnTeamId,
										slug: team.logoSlug,
										size: 28
									)
									Text(team.fullName)
										.font(.subheadline.weight(.medium))
									Spacer()
									if session.isFavorite(league: session.league, teamId: team.espnTeamId) {
										Image(systemName: "star.fill")
											.font(.caption)
											.foregroundStyle(.yellow)
									}
								}
							}
						}
					}
				}
			}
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
