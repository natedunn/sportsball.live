import SwiftUI

struct TeamBrandEntry {
	let espnTeamId: String
	let abbreviation: String
	let logoSlug: String
	let darkHex: String
	let lightHex: String
	let fullName: String
}

enum TeamDirectory {
	static func entry(league: League, abbreviation: String? = nil, espnTeamId: String? = nil) -> TeamBrandEntry? {
		let table = entries(for: league)
		if let espnTeamId, let match = table.first(where: { $0.espnTeamId == espnTeamId }) {
			return match
		}
		if let abbr = abbreviation?.uppercased(), let match = table.first(where: { $0.abbreviation == abbr }) {
			return match
		}
		return nil
	}

	static func logoSlug(league: League, abbreviation: String?, espnTeamId: String? = nil, fallbackSlug: String? = nil) -> String {
		if let match = entry(league: league, abbreviation: abbreviation, espnTeamId: espnTeamId) {
			return match.logoSlug
		}
		if let fallbackSlug, !fallbackSlug.isEmpty {
			return fallbackSlug.lowercased()
		}
		return (abbreviation ?? "").lowercased()
	}

	static func logoURL(league: League, abbreviation: String?, espnTeamId: String? = nil, fallbackSlug: String? = nil) -> URL? {
		let slug = logoSlug(league: league, abbreviation: abbreviation, espnTeamId: espnTeamId, fallbackSlug: fallbackSlug)
		guard !slug.isEmpty else { return nil }
		return URL(string: "\(AppSession.webBaseURL)/api/\(league.rawValue)/logo/\(slug)")
	}

	static func headshotURL(espnPlayerId: String, fallback: String? = nil) -> URL? {
		if espnPlayerId.allSatisfy(\.isNumber), !espnPlayerId.isEmpty {
			return URL(string: "\(AppSession.webBaseURL)/api/headshot/\(espnPlayerId)")
		}
		if let fallback, !fallback.isEmpty {
			return URL(string: fallback)
		}
		return nil
	}

	static func color(league: League, abbreviation: String?, espnTeamId: String? = nil, colorScheme: ColorScheme) -> Color {
		guard let match = entry(league: league, abbreviation: abbreviation, espnTeamId: espnTeamId) else {
			return .accentColor
		}
		let hex = colorScheme == .dark ? match.darkHex : match.lightHex
		return Color(hex: hex) ?? .accentColor
	}

	static func entries(for league: League) -> [TeamBrandEntry] {
		switch league {
		case .nba: nbaTeams
		case .wnba: wnbaTeams
		case .gleague: gleagueTeams
		}
	}

	private static let nbaTeams: [TeamBrandEntry] = [
		.init(espnTeamId: "1", abbreviation: "ATL", logoSlug: "atl", darkHex: "C8102E", lightHex: "C8102E", fullName: "Atlanta Hawks"),
		.init(espnTeamId: "2", abbreviation: "BOS", logoSlug: "bos", darkHex: "008348", lightHex: "008348", fullName: "Boston Celtics"),
		.init(espnTeamId: "17", abbreviation: "BKN", logoSlug: "bkn", darkHex: "FFFFFF", lightHex: "000000", fullName: "Brooklyn Nets"),
		.init(espnTeamId: "30", abbreviation: "CHA", logoSlug: "cha", darkHex: "008CA8", lightHex: "008CA8", fullName: "Charlotte Hornets"),
		.init(espnTeamId: "4", abbreviation: "CHI", logoSlug: "chi", darkHex: "CE1141", lightHex: "CE1141", fullName: "Chicago Bulls"),
		.init(espnTeamId: "5", abbreviation: "CLE", logoSlug: "cle", darkHex: "BC945C", lightHex: "860038", fullName: "Cleveland Cavaliers"),
		.init(espnTeamId: "6", abbreviation: "DAL", logoSlug: "dal", darkHex: "0064B1", lightHex: "0064B1", fullName: "Dallas Mavericks"),
		.init(espnTeamId: "7", abbreviation: "DEN", logoSlug: "den", darkHex: "FEC524", lightHex: "0E2240", fullName: "Denver Nuggets"),
		.init(espnTeamId: "8", abbreviation: "DET", logoSlug: "det", darkHex: "C8102E", lightHex: "1D428A", fullName: "Detroit Pistons"),
		.init(espnTeamId: "9", abbreviation: "GSW", logoSlug: "gs", darkHex: "FDB927", lightHex: "1D428A", fullName: "Golden State Warriors"),
		.init(espnTeamId: "10", abbreviation: "HOU", logoSlug: "hou", darkHex: "CE0E2D", lightHex: "CE0E2D", fullName: "Houston Rockets"),
		.init(espnTeamId: "11", abbreviation: "IND", logoSlug: "ind", darkHex: "FFD520", lightHex: "0C2340", fullName: "Indiana Pacers"),
		.init(espnTeamId: "12", abbreviation: "LAC", logoSlug: "lac", darkHex: "C8102E", lightHex: "12173F", fullName: "LA Clippers"),
		.init(espnTeamId: "13", abbreviation: "LAL", logoSlug: "lal", darkHex: "FDB927", lightHex: "552583", fullName: "Los Angeles Lakers"),
		.init(espnTeamId: "29", abbreviation: "MEM", logoSlug: "mem", darkHex: "5D76A9", lightHex: "5D76A9", fullName: "Memphis Grizzlies"),
		.init(espnTeamId: "14", abbreviation: "MIA", logoSlug: "mia", darkHex: "AD223E", lightHex: "98002E", fullName: "Miami Heat"),
		.init(espnTeamId: "15", abbreviation: "MIL", logoSlug: "mil", darkHex: "EEE1C6", lightHex: "00471B", fullName: "Milwaukee Bucks"),
		.init(espnTeamId: "16", abbreviation: "MIN", logoSlug: "min", darkHex: "266092", lightHex: "266092", fullName: "Minnesota Timberwolves"),
		.init(espnTeamId: "3", abbreviation: "NOP", logoSlug: "no", darkHex: "B4975A", lightHex: "0A2240", fullName: "New Orleans Pelicans"),
		.init(espnTeamId: "18", abbreviation: "NYK", logoSlug: "ny", darkHex: "F58426", lightHex: "1D428A", fullName: "New York Knicks"),
		.init(espnTeamId: "25", abbreviation: "OKC", logoSlug: "okc", darkHex: "007AC1", lightHex: "007AC1", fullName: "Oklahoma City Thunder"),
		.init(espnTeamId: "19", abbreviation: "ORL", logoSlug: "orl", darkHex: "0B56BC", lightHex: "0150B5", fullName: "Orlando Magic"),
		.init(espnTeamId: "20", abbreviation: "PHI", logoSlug: "phi", darkHex: "E01234", lightHex: "1D428A", fullName: "Philadelphia 76ers"),
		.init(espnTeamId: "21", abbreviation: "PHX", logoSlug: "phx", darkHex: "FFA400", lightHex: "E56020", fullName: "Phoenix Suns"),
		.init(espnTeamId: "22", abbreviation: "POR", logoSlug: "por", darkHex: "E03A3E", lightHex: "E03A3E", fullName: "Portland Trail Blazers"),
		.init(espnTeamId: "23", abbreviation: "SAC", logoSlug: "sac", darkHex: "74479D", lightHex: "5A2D81", fullName: "Sacramento Kings"),
		.init(espnTeamId: "24", abbreviation: "SAS", logoSlug: "sa", darkHex: "C4CED4", lightHex: "000000", fullName: "San Antonio Spurs"),
		.init(espnTeamId: "28", abbreviation: "TOR", logoSlug: "tor", darkHex: "D91244", lightHex: "D91244", fullName: "Toronto Raptors"),
		.init(espnTeamId: "26", abbreviation: "UTA", logoSlug: "utah", darkHex: "743CBC", lightHex: "4E008E", fullName: "Utah Jazz"),
		.init(espnTeamId: "27", abbreviation: "WAS", logoSlug: "wsh", darkHex: "E31837", lightHex: "E31837", fullName: "Washington Wizards"),
	]

	private static let wnbaTeams: [TeamBrandEntry] = [
		.init(espnTeamId: "20", abbreviation: "ATL", logoSlug: "atl", darkHex: "E31837", lightHex: "E31837", fullName: "Atlanta Dream"),
		.init(espnTeamId: "19", abbreviation: "CHI", logoSlug: "chi", darkHex: "5091CD", lightHex: "5091CD", fullName: "Chicago Sky"),
		.init(espnTeamId: "18", abbreviation: "CON", logoSlug: "con", darkHex: "F05023", lightHex: "F05023", fullName: "Connecticut Sun"),
		.init(espnTeamId: "3", abbreviation: "DAL", logoSlug: "dal", darkHex: "00AFE9", lightHex: "002B5C", fullName: "Dallas Wings"),
		.init(espnTeamId: "129689", abbreviation: "GSV", logoSlug: "gs", darkHex: "B38FCF", lightHex: "AA86C5", fullName: "Golden State Valkyries"),
		.init(espnTeamId: "5", abbreviation: "IND", logoSlug: "ind", darkHex: "E03A3E", lightHex: "002D62", fullName: "Indiana Fever"),
		.init(espnTeamId: "17", abbreviation: "LVA", logoSlug: "lv", darkHex: "A7A8AA", lightHex: "000000", fullName: "Las Vegas Aces"),
		.init(espnTeamId: "6", abbreviation: "LAS", logoSlug: "la", darkHex: "FDB927", lightHex: "552583", fullName: "Los Angeles Sparks"),
		.init(espnTeamId: "8", abbreviation: "MIN", logoSlug: "min", darkHex: "266092", lightHex: "266092", fullName: "Minnesota Lynx"),
		.init(espnTeamId: "9", abbreviation: "NYL", logoSlug: "ny", darkHex: "86CEBC", lightHex: "5AA191", fullName: "New York Liberty"),
		.init(espnTeamId: "11", abbreviation: "PHX", logoSlug: "phx", darkHex: "FA4B0A", lightHex: "3C286E", fullName: "Phoenix Mercury"),
		.init(espnTeamId: "132052", abbreviation: "POR", logoSlug: "por", darkHex: "F02893", lightHex: "F02893", fullName: "Portland Fire"),
		.init(espnTeamId: "14", abbreviation: "SEA", logoSlug: "sea", darkHex: "3C6345", lightHex: "2C5235", fullName: "Seattle Storm"),
		.init(espnTeamId: "131935", abbreviation: "TOR", logoSlug: "tor", darkHex: "794D68", lightHex: "451D37", fullName: "Toronto Tempo"),
		.init(espnTeamId: "16", abbreviation: "WAS", logoSlug: "wsh", darkHex: "E03A3E", lightHex: "E03A3E", fullName: "Washington Mystics"),
	]

	private static let gleagueTeams: [TeamBrandEntry] = [
		.init(espnTeamId: "2", abbreviation: "AUS", logoSlug: "aus", darkHex: "C4CED4", lightHex: "000000", fullName: "Austin Spurs"),
		.init(espnTeamId: "6", abbreviation: "BIR", logoSlug: "bir", darkHex: "B4975A", lightHex: "002A5C", fullName: "Birmingham Squadron"),
		.init(espnTeamId: "4", abbreviation: "CAP", logoSlug: "cap", darkHex: "E31837", lightHex: "002B5C", fullName: "Capital City Go-Go"),
		.init(espnTeamId: "3", abbreviation: "CLC", logoSlug: "clc", darkHex: "A72B51", lightHex: "880039", fullName: "Cleveland Charge"),
		.init(espnTeamId: "28", abbreviation: "CPS", logoSlug: "cps", darkHex: "CB0E2D", lightHex: "CB0E2D", fullName: "College Park Skyhawks"),
		.init(espnTeamId: "5", abbreviation: "DEL", logoSlug: "del", darkHex: "036AB6", lightHex: "036AB6", fullName: "Delaware Blue Coats"),
		.init(espnTeamId: "8", abbreviation: "GRD", logoSlug: "grd", darkHex: "FDC923", lightHex: "102341", fullName: "Grand Rapids Gold"),
		.init(espnTeamId: "9", abbreviation: "GBO", logoSlug: "gbo", darkHex: "007BBC", lightHex: "007BBC", fullName: "Greensboro Swarm"),
		.init(espnTeamId: "10", abbreviation: "IWA", logoSlug: "iwa", darkHex: "236192", lightHex: "0C2340", fullName: "Iowa Wolves"),
		.init(espnTeamId: "12", abbreviation: "LIN", logoSlug: "lin", darkHex: "006BB6", lightHex: "006BB6", fullName: "Long Island Nets"),
		.init(espnTeamId: "13", abbreviation: "MNE", logoSlug: "mne", darkHex: "066835", lightHex: "006532", fullName: "Maine Celtics"),
		.init(espnTeamId: "14", abbreviation: "MHU", logoSlug: "mhu", darkHex: "E2231A", lightHex: "E2231A", fullName: "Memphis Hustle"),
		.init(espnTeamId: "124612", abbreviation: "MXC", logoSlug: "mxc", darkHex: "4255A2", lightHex: "3A4C98", fullName: "Mexico City Capitanes"),
		.init(espnTeamId: "15", abbreviation: "MCC", logoSlug: "mcc", darkHex: "C80F2D", lightHex: "C80F2D", fullName: "Motor City Cruise"),
		.init(espnTeamId: "7", abbreviation: "NOB", logoSlug: "nob", darkHex: "00B0ED", lightHex: "002D62", fullName: "Noblesville Boom"),
		.init(espnTeamId: "16", abbreviation: "OKL", logoSlug: "okl", darkHex: "007AC1", lightHex: "007AC1", fullName: "Oklahoma City Blue"),
		.init(espnTeamId: "11", abbreviation: "OSC", logoSlug: "osc", darkHex: "0A56BC", lightHex: "0050B5", fullName: "Osceola Magic"),
		.init(espnTeamId: "17", abbreviation: "RAP", logoSlug: "rap", darkHex: "CE1141", lightHex: "CE1141", fullName: "Raptors 905"),
		.init(espnTeamId: "18", abbreviation: "RGV", logoSlug: "rgv", darkHex: "CE1141", lightHex: "CE1141", fullName: "Rio Grande Valley Vipers"),
		.init(espnTeamId: "128019", abbreviation: "RCY", logoSlug: "rcity", darkHex: "EDDAB1", lightHex: "8B2834", fullName: "Rip City Remix"),
		.init(espnTeamId: "19", abbreviation: "SLC", logoSlug: "slc", darkHex: "713AB9", lightHex: "4E028E", fullName: "Salt Lake City Stars"),
		.init(espnTeamId: "1", abbreviation: "SAN", logoSlug: "san", darkHex: "C8102E", lightHex: "C8102E", fullName: "San Diego Clippers"),
		.init(espnTeamId: "20", abbreviation: "SCW", logoSlug: "scw", darkHex: "FDB927", lightHex: "1D428B", fullName: "Santa Cruz Warriors"),
		.init(espnTeamId: "21", abbreviation: "SXF", logoSlug: "sxf", darkHex: "AD223E", lightHex: "000000", fullName: "Sioux Falls Skyforce"),
		.init(espnTeamId: "22", abbreviation: "SBL", logoSlug: "sbl", darkHex: "FDB927", lightHex: "552583", fullName: "South Bay Lakers"),
		.init(espnTeamId: "23", abbreviation: "STO", logoSlug: "sto", darkHex: "74479D", lightHex: "5A2D81", fullName: "Stockton Kings"),
		.init(espnTeamId: "24", abbreviation: "TEX", logoSlug: "tex", darkHex: "0556BF", lightHex: "0053BC", fullName: "Texas Legends"),
		.init(espnTeamId: "129713", abbreviation: "VAL", logoSlug: "valley", darkHex: "F94C09", lightHex: "3B286F", fullName: "Valley Suns"),
		.init(espnTeamId: "25", abbreviation: "WES", logoSlug: "wes", darkHex: "006BB6", lightHex: "006BB6", fullName: "Westchester Knicks"),
		.init(espnTeamId: "26", abbreviation: "WCB", logoSlug: "wcb", darkHex: "CE1141", lightHex: "CE1141", fullName: "Windy City Bulls"),
		.init(espnTeamId: "27", abbreviation: "WIS", logoSlug: "wis", darkHex: "00471B", lightHex: "00471B", fullName: "Wisconsin Herd"),
	]
}

extension Color {
	init?(hex: String) {
		let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
		guard cleaned.count == 6, let int = UInt64(cleaned, radix: 16) else { return nil }
		let r = Double((int >> 16) & 0xFF) / 255.0
		let g = Double((int >> 8) & 0xFF) / 255.0
		let b = Double(int & 0xFF) / 255.0
		self.init(red: r, green: g, blue: b)
	}
}
