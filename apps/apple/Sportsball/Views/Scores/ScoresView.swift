import ConvexMobile
import SwiftUI

struct ScoresView: View {
	@EnvironmentObject private var session: AppSession
	@Environment(\.colorScheme) private var colorScheme
	@Environment(\.scenePhase) private var scenePhase

	@State private var selectedDate: Date = GameDay.todayDate()
	@State private var showDatePicker = false
	@State private var games: [ScoreboardGame]?
	@State private var loadError: String?

	private var dateKey: String { GameDay.yyyymmdd(from: selectedDate) }
	private var isToday: Bool { Calendar.current.isDate(selectedDate, inSameDayAs: GameDay.todayDate()) }

	private var subscriptionKey: String {
		"\(session.serverURL)|\(session.league.rawValue)|\(dateKey)"
	}

	private var syncTaskKey: String {
		"\(subscriptionKey)|\(scenePhase == .active)|\(games != nil)"
	}

	private var leagueFavorites: [FavoriteTeam] {
		session.favorites.filter { $0.league == session.league.rawValue }
	}

	var body: some View {
		NavigationStack {
			VStack(spacing: 0) {
				datePaginationBar
				Rectangle().fill(SBTheme.subtleBorder(colorScheme)).frame(height: 1)
				contentBody
			}
			.background(SBTheme.background(colorScheme))
			.navigationTitle("Scores")
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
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
			.task(id: syncTaskKey) {
				guard scenePhase == .active, let currentGames = games, !currentGames.isEmpty else { return }
				await runLiveSyncLoop()
			}
		}
	}

	// MARK: - Web-Matched Date Pagination

	private var datePaginationBar: some View {
		HStack(spacing: 8) {
			HStack(spacing: 0) {
				Button {
					withAnimation(.snappy(duration: 0.2)) {
						selectedDate = GameDay.addingDays(-1, to: selectedDate)
					}
				} label: {
					Image(systemName: "chevron.left")
						.font(.system(size: 13, weight: .semibold))
						.frame(width: 36, height: 34)
				}
				.buttonStyle(.plain)
				.accessibilityLabel("Previous day")

				Rectangle().fill(SBTheme.border(colorScheme)).frame(width: 1, height: 34)

				Button {
					showDatePicker = true
				} label: {
					Text(selectedDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year()))
						.font(.system(size: 13, weight: .medium, design: .monospaced))
						.lineLimit(1)
						.frame(maxWidth: .infinity)
						.frame(height: 34)
						.padding(.horizontal, 10)
				}
				.buttonStyle(.plain)

				Rectangle().fill(SBTheme.border(colorScheme)).frame(width: 1, height: 34)

				Button {
					withAnimation(.snappy(duration: 0.2)) {
						selectedDate = GameDay.addingDays(1, to: selectedDate)
					}
				} label: {
					Image(systemName: "chevron.right")
						.font(.system(size: 13, weight: .semibold))
						.frame(width: 36, height: 34)
				}
				.buttonStyle(.plain)
				.accessibilityLabel("Next day")
			}
			.background(SBTheme.card(colorScheme), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
			.overlay(
				RoundedRectangle(cornerRadius: 7, style: .continuous)
					.stroke(SBTheme.border(colorScheme), lineWidth: 1)
			)

			Button {
				withAnimation(.snappy(duration: 0.2)) {
					selectedDate = GameDay.todayDate()
				}
			} label: {
				Text("Today")
					.font(.system(size: 13, weight: .medium))
					.foregroundStyle(isToday ? SBTheme.mutedText(colorScheme) : Color.primary)
					.padding(.horizontal, 12)
					.frame(height: 34)
					.background(SBTheme.card(colorScheme), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
					.overlay(
						RoundedRectangle(cornerRadius: 7, style: .continuous)
							.stroke(SBTheme.border(colorScheme), lineWidth: 1)
					)
			}
			.buttonStyle(.plain)
			.disabled(isToday)
		}
		.padding(.horizontal, 14)
		.padding(.vertical, 10)
		.background(SBTheme.background(colorScheme))
	}

	// MARK: - Content Body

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
				.buttonStyle(.borderedProminent)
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
							Text("No games scheduled for \(selectedDate.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())).")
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
					.padding(14)
				}
			} else {
				ScrollView {
					LazyVStack(spacing: 12) {
						if !leagueFavorites.isEmpty {
							favoritesStrip
						}
						ForEach(sortedGames(games)) { game in
							NavigationLink(value: GameRoute(league: session.league, espnGameId: game.espnGameId)) {
								WebStyleScoreboardCard(
									league: session.league,
									game: game,
									awayFavorited: isFavoriteTeam(game.awayTeam?.espnTeamId),
									homeFavorited: isFavoriteTeam(game.homeTeam?.espnTeamId)
								)
							}
							.buttonStyle(.plain)
						}
					}
					.padding(.horizontal, 14)
					.padding(.vertical, 12)
				}
				.refreshable {
					await LiveScoreSync.syncGames(
						client: session.client,
						league: session.league,
						games: games,
						force: true
					)
				}
			}
		} else {
			VStack(spacing: 10) {
				ProgressView()
					.tint(SBTheme.accent)
				Text("Loading \(session.league.displayName) scoreboard…")
					.font(.system(size: 13, design: .monospaced))
					.foregroundStyle(SBTheme.mutedText(colorScheme))
			}
			.frame(maxWidth: .infinity, maxHeight: .infinity)
		}
	}

	private var favoritesStrip: some View {
		ScrollView(.horizontal, showsIndicators: false) {
			HStack(spacing: 8) {
				ForEach(leagueFavorites) { fav in
					let entry = TeamDirectory.entry(league: session.league, espnTeamId: fav.teamId)
					NavigationLink(value: TeamRoute(league: session.league, espnTeamId: fav.teamId)) {
						HStack(spacing: 6) {
							Image(systemName: "star.fill")
								.font(.system(size: 10))
								.foregroundStyle(SBTheme.accent)
							TeamLogoView(
								league: session.league,
								abbreviation: entry?.abbreviation ?? fav.teamSlug.uppercased(),
								espnTeamId: fav.teamId,
								slug: fav.teamSlug,
								size: 18
							)
							Text(entry?.abbreviation ?? fav.teamSlug.uppercased())
								.font(.system(size: 12, weight: .bold, design: .monospaced))
						}
						.padding(.horizontal, 10)
						.padding(.vertical, 6)
						.background(SBTheme.card(colorScheme), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
						.overlay(
							RoundedRectangle(cornerRadius: 7, style: .continuous)
								.stroke(SBTheme.border(colorScheme), lineWidth: 1)
						)
					}
					.buttonStyle(.plain)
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
				.tint(SBTheme.accent)
				.padding()
				Spacer()
			}
			.background(SBTheme.background(colorScheme))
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

	private func isFavoriteTeam(_ espnTeamId: String?) -> Bool {
		guard let espnTeamId else { return false }
		return leagueFavorites.contains { $0.teamId == espnTeamId }
	}

	private func isFavoriteGame(_ game: ScoreboardGame) -> Bool {
		isFavoriteTeam(game.homeTeam?.espnTeamId) || isFavoriteTeam(game.awayTeam?.espnTeamId)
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

	// MARK: - Convex Subscription + Live Sync Loop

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

	private func runLiveSyncLoop() async {
		while !Task.isCancelled {
			if let current = games {
				await LiveScoreSync.syncGames(
					client: session.client,
					league: session.league,
					games: current
				)
			}
			try? await Task.sleep(for: .seconds(LiveScoreSync.refreshIntervalSeconds))
		}
	}
}

// MARK: - Web-Matched Horizontal Matchup Scoreboard Card

private struct WebStyleScoreboardCard: View {
	@Environment(\.colorScheme) private var colorScheme

	let league: League
	let game: ScoreboardGame
	let awayFavorited: Bool
	let homeFavorited: Bool

	var body: some View {
		SportsballCard {
			HStack(spacing: 0) {
				competitorSide(
					team: game.awayTeam,
					record: game.awayTeamRecord ?? game.awayTeam?.recordString,
					isFavorited: awayFavorited,
					fade: .topLeft
				)

				centerScoreColumn

				competitorSide(
					team: game.homeTeam,
					record: game.homeTeamRecord ?? game.homeTeam?.recordString,
					isFavorited: homeFavorited,
					fade: .topRight
				)
			}
		}
	}

	private func competitorSide(
		team: TeamDoc?,
		record: String?,
		isFavorited: Bool,
		fade: TeamFlickeringGrid.FadeDirection
	) -> some View {
		let teamColor = TeamDirectory.color(
			league: league,
			abbreviation: team?.abbreviation,
			espnTeamId: team?.espnTeamId,
			colorScheme: colorScheme
		)
		let shortName = shortTeamName(team)

		return ZStack {
			TeamFlickeringGrid(color: teamColor, fade: fade, maxOpacity: 0.60)

			VStack(spacing: 6) {
				ZStack(alignment: .topTrailing) {
					TeamLogoView(league: league, team: team, size: 36)
					if isFavorited {
						Image(systemName: "star.fill")
							.font(.system(size: 10))
							.foregroundStyle(SBTheme.accent)
							.offset(x: 4, y: -3)
					}
				}

				VStack(spacing: 1) {
					Text(shortName)
						.font(.system(size: 13, weight: .bold))
						.foregroundStyle(.primary)
						.lineLimit(1)
						.minimumScaleFactor(0.85)

					if let record, !record.isEmpty {
						Text(record)
							.font(.system(size: 12, weight: .regular, design: .monospaced))
							.foregroundStyle(SBTheme.mutedText(colorScheme))
							.lineLimit(1)
					}
				}
			}
			.padding(.horizontal, 8)
			.padding(.vertical, 14)
		}
		.frame(width: 102)
		.clipped()
	}

	private var centerScoreColumn: some View {
		VStack(spacing: 6) {
			if !game.isScheduled, let away = game.awayScore, let home = game.homeScore {
				HStack(spacing: 6) {
					Text("\(away.intValue)")
						.font(.system(size: 24, weight: .bold, design: .monospaced))
						.foregroundStyle(game.homeWon ? SBTheme.mutedText(colorScheme) : Color.primary)
					Text("—")
						.font(.system(size: 18, weight: .bold))
						.foregroundStyle(SBTheme.mutedText(colorScheme).opacity(0.6))
					Text("\(home.intValue)")
						.font(.system(size: 24, weight: .bold, design: .monospaced))
						.foregroundStyle(game.awayWon ? SBTheme.mutedText(colorScheme) : Color.primary)
				}
				.lineLimit(1)
				.minimumScaleFactor(0.8)
			}

			GameStatusBadge(
				eventStatus: game.eventStatus,
				statusDetail: game.statusDetail,
				scheduledStart: game.scheduledStart
			)

			if let series = game.seriesRecord {
				Text("Series \(series.away)–\(series.home)")
					.font(.system(size: 10, weight: .semibold, design: .monospaced))
					.foregroundStyle(SBTheme.mutedText(colorScheme))
			} else if !game.isScheduled {
				Text("Box score")
					.font(.system(size: 11, weight: .medium))
					.foregroundStyle(SBTheme.mutedText(colorScheme))
			}
		}
		.frame(maxWidth: .infinity)
		.padding(.horizontal, 4)
		.padding(.vertical, 12)
	}

	private func shortTeamName(_ team: TeamDoc?) -> String {
		guard let team else { return "TBD" }
		// Strip city prefix when `name` holds full name like "Philadelphia 76ers"
		if !team.location.isEmpty, team.name.lowercased().hasPrefix(team.location.lowercased() + " ") {
			return String(team.name.dropFirst(team.location.count + 1))
		}
		return team.name
	}
}
