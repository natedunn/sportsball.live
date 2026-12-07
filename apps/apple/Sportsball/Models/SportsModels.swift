import Foundation

// MARK: - Navigation Routes

struct GameRoute: Hashable {
	let league: League
	let espnGameId: String
}

struct TeamRoute: Hashable {
	let league: League
	let espnTeamId: String
	let season: String?

	init(league: League, espnTeamId: String, season: String? = nil) {
		self.league = league
		self.espnTeamId = espnTeamId
		self.season = season
	}
}

struct PlayerRoute: Hashable {
	let league: League
	let espnPlayerId: String
	let season: String?

	init(league: League, espnPlayerId: String, season: String? = nil) {
		self.league = league
		self.espnPlayerId = espnPlayerId
		self.season = season
	}
}

// MARK: - Game Day Helpers

enum GameDay {
	/// Scoreboard date rolls over at 3:00 AM in the user's local timezone, matching apps/web/src/lib/date.ts.
	static func todayDate(now: Date = Date()) -> Date {
		Calendar.current.startOfDay(for: now.addingTimeInterval(-3 * 3600))
	}

	static func yyyymmdd(from date: Date) -> String {
		let comps = Calendar.current.dateComponents([.year, .month, .day], from: date)
		return String(format: "%04d%02d%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
	}

	static func date(fromYYYYMMDD str: String) -> Date? {
		guard str.count == 8,
			  let year = Int(str.prefix(4)),
			  let month = Int(str.dropFirst(4).prefix(2)),
			  let day = Int(str.suffix(2)) else {
			return nil
		}
		var comps = DateComponents()
		comps.year = year
		comps.month = month
		comps.day = day
		return Calendar.current.date(from: comps)
	}

	static func addingDays(_ days: Int, to date: Date) -> Date {
		Calendar.current.date(byAdding: .day, value: days, to: date) ?? date
	}

	static func shortLabel(for date: Date) -> String {
		let cal = Calendar.current
		let today = todayDate()
		if cal.isDate(date, inSameDayAs: today) { return "Today" }
		if let yesterday = cal.date(byAdding: .day, value: -1, to: today),
		   cal.isDate(date, inSameDayAs: yesterday) { return "Yesterday" }
		if let tomorrow = cal.date(byAdding: .day, value: 1, to: today),
		   cal.isDate(date, inSameDayAs: tomorrow) { return "Tomorrow" }
		return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
	}

	static func tipOffTime(ms: Double) -> String {
		let date = Date(timeIntervalSince1970: ms / 1000.0)
		return date.formatted(.dateTime.hour().minute())
	}

	static func shortDate(ms: Double) -> String {
		let date = Date(timeIntervalSince1970: ms / 1000.0)
		return date.formatted(.dateTime.month(.abbreviated).day())
	}

	static func fullDateTime(ms: Double) -> String {
		let date = Date(timeIntervalSince1970: ms / 1000.0)
		return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
	}

	static func formatYYYYMMDD(_ str: String) -> String {
		guard let date = date(fromYYYYMMDD: str) else { return str }
		return date.formatted(.dateTime.month(.abbreviated).day())
	}
}

// MARK: - Shared Formatting Helpers

extension Double {
	var intValue: Int { Int(self.rounded()) }
	var oneDecimal: String { String(format: "%.1f", self) }
	var pctString: String { String(format: "%.1f%%", self) }
	var winPctString: String {
		let str = String(format: "%.3f", self)
		return str.hasPrefix("0.") ? String(str.dropFirst()) : str
	}
	var signedOneDecimal: String {
		self >= 0 ? String(format: "+%.1f", self) : String(format: "%.1f", self)
	}
	var signedInt: String {
		let val = intValue
		return val > 0 ? "+\(val)" : "\(val)"
	}
}

// MARK: - Core Convex Models

struct SeriesRecord: Decodable, Hashable {
	let home: String
	let away: String
}

struct TeamDoc: Decodable, Identifiable, Hashable {
	let _id: String
	let espnTeamId: String
	let season: String
	let name: String
	let abbreviation: String
	let location: String
	let slug: String
	let conference: String?
	let division: String?
	let conferenceRank: Double?
	let leagueRank: Double?
	let divisionRank: Double?
	let wins: Double
	let losses: Double
	let winPct: Double?
	let streak: String?
	let homeRecord: String?
	let awayRecord: String?
	let gamesBack: String?
	let last10: String?
	let divisionRecord: String?
	let conferenceRecord: String?

	// Season averages
	let pointsFor: Double?
	let pointsAgainst: Double?
	let margin: Double?
	let pace: Double?
	let offensiveRating: Double?
	let defensiveRating: Double?
	let netRating: Double?
	let fgPct: Double?
	let threePct: Double?
	let ftPct: Double?
	let efgPct: Double?
	let tsPct: Double?
	let rpg: Double?
	let orpg: Double?
	let drpg: Double?
	let apg: Double?
	let tovPg: Double?
	let astToRatio: Double?
	let spg: Double?
	let bpg: Double?

	// League ranks
	let rankPpg: Double?
	let rankOppPpg: Double?
	let rankMargin: Double?
	let rankPace: Double?
	let rankOrtg: Double?
	let rankDrtg: Double?
	let rankNetRtg: Double?
	let rankFgPct: Double?
	let rankThreePct: Double?
	let rankFtPct: Double?
	let rankEfgPct: Double?
	let rankTsPct: Double?
	let rankRpg: Double?
	let rankOrpg: Double?
	let rankDrpg: Double?
	let rankApg: Double?
	let rankTov: Double?
	let rankAstToRatio: Double?
	let rankSpg: Double?
	let rankBpg: Double?

	// Present on getTeam response
	let rankedTeamCount: Double?

	var id: String { _id }
	var fullName: String {
		if name.lowercased().hasPrefix(location.lowercased()) {
			return name
		}
		return "\(location) \(name)"
	}
	var recordString: String { "\(wins.intValue)-\(losses.intValue)" }
	var computedWinPct: Double {
		if let winPct { return winPct }
		let total = wins + losses
		return total > 0 ? wins / total : 0
	}
}

struct ScoreboardGame: Decodable, Identifiable, Hashable {
	let _id: String
	let espnGameId: String
	let season: String
	let seasonType: Double?
	let competitionType: String?
	let gameDate: String
	let scheduledStart: Double
	let eventStatus: String
	let statusDetail: String?
	let venue: String?
	let homeScore: Double?
	let awayScore: Double?
	let homeTeamRecord: String?
	let awayTeamRecord: String?
	let lastFetchedAt: Double?
	let homeTeam: TeamDoc?
	let awayTeam: TeamDoc?
	let seriesRecord: SeriesRecord?

	var id: String { espnGameId }

	var isLive: Bool {
		switch eventStatus {
		case "in_progress", "halftime", "end_of_period", "overtime": return true
		default: return false
		}
	}

	var isCompleted: Bool { eventStatus == "completed" }
	var isScheduled: Bool { eventStatus == "scheduled" }

	var homeWon: Bool {
		guard isCompleted, let h = homeScore, let a = awayScore else { return false }
		return h > a
	}

	var awayWon: Bool {
		guard isCompleted, let h = homeScore, let a = awayScore else { return false }
		return a > h
	}
}

struct GameEventDoc: Decodable, Hashable {
	let _id: String
	let espnGameId: String
	let season: String
	let seasonType: Double?
	let gameDate: String
	let scheduledStart: Double
	let eventStatus: String
	let statusDetail: String?
	let venue: String?
	let homeScore: Double?
	let awayScore: Double?
	let homeTeamRecord: String?
	let awayTeamRecord: String?
	let lastFetchedAt: Double?

	var isLive: Bool {
		switch eventStatus {
		case "in_progress", "halftime", "end_of_period", "overtime": return true
		default: return false
		}
	}

	var isCompleted: Bool { eventStatus == "completed" }
}

struct TeamEventDoc: Decodable, Hashable {
	let _id: String
	let isHome: Bool
	let score: Double
	let winner: Bool?
	let fieldGoalsMade: Double
	let fieldGoalsAttempted: Double
	let fieldGoalPct: Double
	let threePointMade: Double
	let threePointAttempted: Double
	let threePointPct: Double
	let freeThrowsMade: Double
	let freeThrowsAttempted: Double
	let freeThrowPct: Double
	let totalRebounds: Double
	let offensiveRebounds: Double
	let defensiveRebounds: Double
	let assists: Double
	let steals: Double
	let blocks: Double
	let turnovers: Double
	let fouls: Double
	let pointsInPaint: Double?
	let fastBreakPoints: Double?
	let largestLead: Double?
	let pace: Double?
	let offensiveRating: Double?
	let defensiveRating: Double?
	let netRating: Double?
	let efgPct: Double?
	let tsPct: Double?
}

struct PlayerDoc: Decodable, Identifiable, Hashable {
	let _id: String
	let espnPlayerId: String
	let season: String
	let name: String
	let firstName: String?
	let lastName: String?
	let jersey: String?
	let position: String?
	let headshot: String?
	let height: String?
	let weight: String?
	let age: Double?
	let college: String?
	let gamesPlayed: Double?
	let gamesStarted: Double?
	let minutesPerGame: Double?
	let pointsPerGame: Double?
	let reboundsPerGame: Double?
	let assistsPerGame: Double?
	let stealsPerGame: Double?
	let blocksPerGame: Double?
	let turnoversPerGame: Double?
	let fieldGoalPct: Double?
	let threePointPct: Double?
	let freeThrowPct: Double?

	var id: String { _id }

	var shortName: String {
		if let first = firstName, let last = lastName, !first.isEmpty, !last.isEmpty {
			return "\(first.prefix(1)). \(last)"
		}
		let parts = name.split(separator: " ")
		if parts.count >= 2, let first = parts.first {
			return "\(first.prefix(1)). \(parts.dropFirst().joined(separator: " "))"
		}
		return name
	}
}

struct PlayerEventDoc: Decodable, Identifiable, Hashable {
	let _id: String
	let starter: Bool
	let active: Bool
	let minutes: Double
	let points: Double
	let totalRebounds: Double
	let offensiveRebounds: Double
	let defensiveRebounds: Double
	let assists: Double
	let steals: Double
	let blocks: Double
	let turnovers: Double
	let fouls: Double
	let fieldGoalsMade: Double
	let fieldGoalsAttempted: Double
	let threePointMade: Double
	let threePointAttempted: Double
	let freeThrowsMade: Double
	let freeThrowsAttempted: Double
	let plusMinus: Double?
	let player: PlayerDoc?

	var id: String { _id }

	var played: Bool {
		minutes > 0 || points > 0 || fieldGoalsAttempted > 0 || freeThrowsAttempted > 0 ||
		totalRebounds > 0 || assists > 0 || steals > 0 || blocks > 0 || turnovers > 0 || fouls > 0
	}
}

struct GameDetailsResponse: Decodable {
	let game: GameEventDoc
	let homeTeam: TeamDoc?
	let awayTeam: TeamDoc?
	let homeTeamEvent: TeamEventDoc?
	let awayTeamEvent: TeamEventDoc?
	let homePlayerEvents: [PlayerEventDoc]
	let awayPlayerEvents: [PlayerEventDoc]
	let seriesRecord: SeriesRecord?
}

// MARK: - Standings, Leaders & Playoffs

struct StandingsResponse: Decodable {
	let eastern: [TeamDoc]
	let western: [TeamDoc]
}

struct LeaderPlayer: Decodable, Identifiable {
	let _id: String
	let espnPlayerId: String
	let name: String
	let position: String?
	let jersey: String?
	let headshot: String?
	let gamesPlayed: Double?
	let minutesPerGame: Double?
	let pointsPerGame: Double?
	let reboundsPerGame: Double?
	let assistsPerGame: Double?
	let stealsPerGame: Double?
	let blocksPerGame: Double?
	let fieldGoalPct: Double?
	let threePointPct: Double?
	let freeThrowPct: Double?
	let team: TeamDoc?

	var id: String { _id }
}

struct PlayoffBracketTeam: Decodable, Identifiable, Hashable {
	let espnTeamId: String
	let name: String
	let abbreviation: String
	let location: String
	let conference: String?
	let conferenceRank: Double?
	let wins: Double?
	let losses: Double?

	var id: String { espnTeamId }
}

struct PlayoffBracketGame: Decodable, Identifiable {
	let espnGameId: String
	let gameDate: String
	let scheduledStart: Double
	let eventStatus: String
	let homeScore: Double?
	let awayScore: Double?
	let homeTeam: PlayoffBracketTeam?
	let awayTeam: PlayoffBracketTeam?

	var id: String { espnGameId }
}

struct PlayoffBracketResponse: Decodable {
	let games: [PlayoffBracketGame]
	let teams: [PlayoffBracketTeam]
}

// MARK: - Team Schedule & Injuries

struct TeamScheduleGame: Decodable, Identifiable {
	let _id: String
	let espnGameId: String
	let season: String
	let gameDate: String
	let scheduledStart: Double
	let eventStatus: String
	let statusDetail: String?
	let homeScore: Double?
	let awayScore: Double?
	let isHome: Bool
	let opponent: TeamDoc?

	var id: String { espnGameId }
	var isCompleted: Bool { eventStatus == "completed" }
	var isLive: Bool {
		switch eventStatus {
		case "in_progress", "halftime", "end_of_period", "overtime": return true
		default: return false
		}
	}

	var teamScore: Double? { isHome ? homeScore : awayScore }
	var oppScore: Double? { isHome ? awayScore : homeScore }

	var didWin: Bool? {
		guard isCompleted, let ts = teamScore, let os = oppScore else { return nil }
		return ts > os
	}
}

struct InjuryEntry: Decodable, Identifiable, Hashable {
	let espnTeamId: String
	let espnInjuryId: String
	let espnPlayerId: String?
	let name: String
	let position: String?
	let headshot: String?
	let status: String
	let description: String?
	let shortComment: String?
	let returnDate: String?
	let reportedAt: String?

	var id: String { espnInjuryId }
}

struct TeamInjuriesResponse: Decodable {
	let updatedAt: Double?
	let players: [InjuryEntry]
}

// MARK: - Player Details & Games

struct PlayerDraftInfo: Decodable {
	let year: Double
	let round: Double
	let pick: Double
	let team: String?
}

struct PlayerBio: Decodable {
	let birthDate: String?
	let age: Double?
	let college: String?
	let draft: PlayerDraftInfo?
	let experienceYears: Double?
	let height: String?
	let weight: String?
}

struct PlayerBasicStats: Decodable {
	let games: Double
	let points: Double
	let rebounds: Double
	let assists: Double
	let steals: Double
	let blocks: Double
	let minutes: Double
	let turnovers: Double
}

struct PlayerShootingStats: Decodable {
	let fieldGoalPct: Double
	let threePointPct: Double
	let freeThrowPct: Double
	let effectiveFgPct: Double
}

struct PlayerCalculatedStats: Decodable {
	let trueShootingPct: Double
	let efficiency: Double
	let assistToTurnover: Double
}

struct PlayerProfilePayload: Decodable, Identifiable {
	let id: String
	let name: String
	let team: String
	let position: String
	let headshot: String?
	let bio: PlayerBio
	let basicStats: PlayerBasicStats
	let shooting: PlayerShootingStats
	let calculatedStats: PlayerCalculatedStats
}

struct PlayerCurrentInjury: Decodable {
	let status: String
	let description: String?
	let shortComment: String?
}

struct PlayerInjuryReport: Decodable {
	let updatedAt: Double?
	let injury: PlayerCurrentInjury?
}

struct PlayerDetailsResponse: Decodable {
	let player: PlayerProfilePayload
	let teammates: [PlayerProfilePayload]
	let injuryReport: PlayerInjuryReport?
}

struct PlayerGameRow: Decodable, Identifiable {
	let espnGameId: String
	let gameDate: String
	let scheduledStart: Double
	let phase: String
	let isHome: Bool
	let teamAbbreviation: String
	let opponent: String
	let teamScore: Double
	let oppScore: Double
	let starter: Bool
	let min: Double
	let pts: Double
	let reb: Double
	let oreb: Double
	let dreb: Double
	let ast: Double
	let stl: Double
	let blk: Double
	let tov: Double
	let pf: Double
	let fgm: Double
	let fga: Double
	let tpm: Double
	let tpa: Double
	let ftm: Double
	let fta: Double
	let plusMinus: Double?
	let missedReason: String?

	var id: String { espnGameId }
	var won: Bool { teamScore > oppScore }
}

struct PlayerInjuryHistoryItem: Decodable, Identifiable {
	let label: String
	let startDate: String
	let endDate: String
	let games: Double
	let ongoing: Bool

	var id: String { "\(label)-\(startDate)" }
}

struct PlayerGamesResponse: Decodable {
	let rows: [PlayerGameRow]
	let page: Double
	let pageCount: Double
	let total: Double
	let played: Double
	let started: Double
	let missed: Double
	let missedToInjury: Double
	let availability: Double?
	let injuries: [PlayerInjuryHistoryItem]
}

struct PlayerSearchResult: Decodable, Identifiable, Hashable {
	let id: String
	let name: String
	let team: String
	let position: String
}
