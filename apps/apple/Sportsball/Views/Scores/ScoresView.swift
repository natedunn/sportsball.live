import ConvexMobile
import SwiftUI

struct ScoresView: View {
	@EnvironmentObject private var session: AppSession

	@State private var selectedDate: Date = GameDay.todayDate()
	@State private var showDatePicker = false
	@State private var games: [ScoreboardGame]?
	@State private var loadError: String?

	private var dateKey: String { GameDay.yyyymmdd(from: selectedDate) }
	private var isToday: Bool { Calendar.current.isDate(selectedDate, inSameDayAs: GameDay.todayDate()) }

	private var subscriptionKey: String {
		"\(session.serverURL)|\(session.league.rawValue)|\(dateKey)"
	}

	private var leagueFavorites: [FavoriteTeam] {
		session.favorites.filter { $0.league == session.league.rawValue }
	}

	var body: some View {
		NavigationStack {
			VStack(spacing: 0) {
				dateNavigationBar
				Divider()
				contentBody
			}
			.background(Color(.systemGroupedBackground))
			.navigationTitle("Scores")
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .topBarLeading) {
					if !isToday {
						Button("Today") {
							withAnimation(.snappy) {
								selectedDate = GameDay.todayDate()
							}
						}
						.font(.subheadline.weight(.medium))
					}
				}
				ToolbarItem(placement: .topBarTrailing) {
					LeaguePickerMenu()
				}
			}
			.sportsballNavigationDestinations()
			.sheet(isPresented: $showDatePicker) {
				datePickerSheet
			}
			.task(id: subscriptionKey) {
				await subscribeToScoreboard()
			}
		}
	}

	private var dateNavigationBar: some View {
		HStack(spacing: 12) {
			Button {
				withAnimation(.snappy) {
					selectedDate = GameDay.addingDays(-1, to: selectedDate)
				}
			} label: {
				Image(systemName: "chevron.left")
					.font(.subheadline.weight(.semibold))
					.frame(width: 34, height: 34)
					.background(Color(.secondarySystemGroupedBackground), in: Circle())
			}
			.buttonStyle(.plain)
			.accessibilityLabel("Previous day")

			Spacer()

			Button {
				showDatePicker = true
			} label: {
				HStack(spacing: 6) {
					Text(GameDay.shortLabel(for: selectedDate))
						.font(.headline)
					Image(systemName: "calendar")
						.font(.caption.weight(.semibold))
						.foregroundStyle(.secondary)
				}
				.padding(.horizontal, 12)
				.padding(.vertical, 6)
				.background(Color(.secondarySystemGroupedBackground), in: Capsule())
			}
			.buttonStyle(.plain)

			Spacer()

			Button {
				withAnimation(.snappy) {
					selectedDate = GameDay.addingDays(1, to: selectedDate)
				}
			} label: {
				Image(systemName: "chevron.right")
					.font(.subheadline.weight(.semibold))
					.frame(width: 34, height: 34)
					.background(Color(.secondarySystemGroupedBackground), in: Circle())
			}
			.buttonStyle(.plain)
			.accessibilityLabel("Next day")
		}
		.padding(.horizontal, 16)
		.padding(.vertical, 10)
		.background(Color(.systemBackground))
	}

	@ViewBuilder
	private var contentBody: some View {
		if let loadError {
			ContentUnavailableView {
				Label("Couldn't Load Scores", systemImage: "exclamationmark.triangle")
			} description: {
				Text(loadError)
			} actions: {
				Button("Try Again") {
					Task { await subscribeToScoreboard() }
				}
			}
		} else if let games {
			if games.isEmpty {
				ScrollView {
					VStack(spacing: 16) {
						if !leagueFavorites.isEmpty {
							favoritesStrip
						}
						ContentUnavailableView {
							Label("No \(session.league.displayName) Games", systemImage: "sportscourt")
						} description: {
							Text("There are no games scheduled for \(selectedDate.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())).")
						} actions: {
							if !isToday {
								Button("Jump to Today") {
									selectedDate = GameDay.todayDate()
								}
								.buttonStyle(.borderedProminent)
							}
						}
						.padding(.top, 40)
					}
					.padding(16)
				}
			} else {
				ScrollView {
					LazyVStack(spacing: 12) {
						if !leagueFavorites.isEmpty {
							favoritesStrip
						}
						ForEach(sortedGames(games)) { game in
							NavigationLink(value: GameRoute(league: session.league, espnGameId: game.espnGameId)) {
								ScoreboardGameCard(
									league: session.league,
									game: game,
									isFavoriteGame: isFavoriteGame(game)
								)
							}
							.buttonStyle(.plain)
						}
					}
					.padding(.horizontal, 16)
					.padding(.vertical, 12)
				}
			}
		} else {
			VStack(spacing: 12) {
				ProgressView()
				Text("Loading \(session.league.displayName) scoreboard…")
					.font(.subheadline)
					.foregroundStyle(.secondary)
			}
			.frame(maxWidth: .infinity, maxHeight: .infinity)
		}
	}

	private var favoritesStrip: some View {
		VStack(alignment: .leading, spacing: 8) {
			Text("Favorites")
				.font(.caption.weight(.semibold))
				.foregroundStyle(.secondary)
				.textCase(.uppercase)
				.padding(.horizontal, 4)

			ScrollView(.horizontal, showsIndicators: false) {
				HStack(spacing: 10) {
					ForEach(leagueFavorites) { fav in
						let entry = TeamDirectory.entry(league: session.league, espnTeamId: fav.teamId)
						NavigationLink(value: TeamRoute(league: session.league, espnTeamId: fav.teamId)) {
							HStack(spacing: 6) {
								TeamLogoView(
									league: session.league,
									abbreviation: entry?.abbreviation ?? fav.teamSlug.uppercased(),
									espnTeamId: fav.teamId,
									slug: fav.teamSlug,
									size: 22
								)
								Text(entry?.abbreviation ?? fav.teamSlug.uppercased())
									.font(.caption.weight(.bold))
							}
							.padding(.horizontal, 10)
							.padding(.vertical, 6)
							.background(Color(.secondarySystemGroupedBackground), in: Capsule())
						}
						.buttonStyle(.plain)
					}
				}
			}
		}
	}

	private var datePickerSheet: some View {
		NavigationStack {
			VStack {
				DatePicker(
					"Game Date",
					selection: $selectedDate,
					displayedComponents: [.date]
				)
				.datePickerStyle(.graphical)
				.padding()
				Spacer()
			}
			.navigationTitle("Select Date")
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .topBarLeading) {
					Button("Today") {
						selectedDate = GameDay.todayDate()
						showDatePicker = false
					}
				}
				ToolbarItem(placement: .topBarTrailing) {
					Button("Done") {
						showDatePicker = false
					}
					.fontWeight(.semibold)
				}
			}
		}
		.presentationDetents([.medium, .large])
	}

	private func isFavoriteGame(_ game: ScoreboardGame) -> Bool {
		let favIds = Set(leagueFavorites.map(\.teamId))
		guard !favIds.isEmpty else { return false }
		if let homeId = game.homeTeam?.espnTeamId, favIds.contains(homeId) { return true }
		if let awayId = game.awayTeam?.espnTeamId, favIds.contains(awayId) { return true }
		return false
	}

	private func sortedGames(_ list: [ScoreboardGame]) -> [ScoreboardGame] {
		func statusPriority(_ g: ScoreboardGame) -> Int {
			if g.isLive { return 0 }
			if g.isScheduled { return 1 }
			if g.isCompleted { return 2 }
			return 3
		}
		return list.sorted { lhs, rhs in
			let lf = isFavoriteGame(lhs)
			let rf = isFavoriteGame(rhs)
			if lf != rf { return lf }
			let lp = statusPriority(lhs)
			let rp = statusPriority(rhs)
			if lp != rp { return lp < rp }
			return lhs.scheduledStart < rhs.scheduledStart
		}
	}

	private func subscribeToScoreboard() async {
		games = nil
		loadError = nil
		let queryName = "\(session.league.convexPrefix)/queries:getScoreboard"
		let stream = session.client
			.subscribe(
				to: queryName,
				with: ["gameDate": dateKey],
				yielding: [ScoreboardGame].self
			)
			.values

		do {
			for try await value in stream {
				if Task.isCancelled { break }
				games = value
				loadError = nil
			}
		} catch {
			if !Task.isCancelled {
				loadError = error.localizedDescription
			}
		}
	}
}

private struct ScoreboardGameCard: View {
	let league: League
	let game: ScoreboardGame
	let isFavoriteGame: Bool

	var body: some View {
		VStack(spacing: 12) {
			HStack {
				GameStatusBadge(
					eventStatus: game.eventStatus,
					statusDetail: game.statusDetail,
					scheduledStart: game.scheduledStart
				)
				if isFavoriteGame {
					Image(systemName: "star.fill")
						.font(.caption2)
						.foregroundStyle(.yellow)
				}
				Spacer()
				if let series = game.seriesRecord {
					Text("Series \(series.away) / \(series.home)")
						.font(.caption2.weight(.semibold))
						.foregroundStyle(.secondary)
				} else if let venue = game.venue, !venue.isEmpty {
					Text(venue)
						.font(.caption2)
						.foregroundStyle(.tertiary)
						.lineLimit(1)
				}
			}

			VStack(spacing: 10) {
				teamRow(
					team: game.awayTeam,
					score: game.awayScore,
					record: game.awayTeamRecord ?? game.awayTeam?.recordString,
					isWinner: game.awayWon,
					isLoser: game.homeWon
				)
				teamRow(
					team: game.homeTeam,
					score: game.homeScore,
					record: game.homeTeamRecord ?? game.homeTeam?.recordString,
					isWinner: game.homeWon,
					isLoser: game.awayWon
				)
			}
		}
		.padding(14)
		.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
		.overlay {
			if game.isLive {
				RoundedRectangle(cornerRadius: 16, style: .continuous)
					.stroke(Color.red.opacity(0.35), lineWidth: 1)
			}
		}
	}

	private func teamRow(
		team: TeamDoc?,
		score: Double?,
		record: String?,
		isWinner: Bool,
		isLoser: Bool
	) -> some View {
		HStack(spacing: 12) {
			TeamLogoView(league: league, team: team, size: 32)

			VStack(alignment: .leading, spacing: 2) {
				Text(team?.name ?? "TBD")
					.font(.body.weight(isWinner ? .bold : .semibold))
					.foregroundStyle(isLoser ? .secondary : .primary)
					.lineLimit(1)

				HStack(spacing: 6) {
					if let abbr = team?.abbreviation {
						Text(abbr)
							.font(.caption.weight(.medium))
							.foregroundStyle(.secondary)
					}
					if let record, !record.isEmpty {
						Text(record)
							.font(.caption)
							.foregroundStyle(.tertiary)
							.monospacedDigit()
					}
				}
			}

			Spacer()

			if !game.isScheduled, let score {
				Text("\(score.intValue)")
					.font(.title2.weight(isWinner ? .bold : .semibold))
					.foregroundStyle(isLoser ? .secondary : .primary)
					.monospacedDigit()
			}
		}
	}
}
