// Shared release-notes format for changes.mjs and release.mjs.
//
//   ## 1.14.0                                   a release (CHANGELOG.md only)
//
//   Released 2026-12-07                         its date, written by pnpm release
//
//   ### New                                     New, Improvements, Fixes
//
//   - **Web, iOS:** Something you can do now.   platforms, comma-separated

export const SECTIONS = ["New", "Improvements", "Fixes"];
export const PLATFORMS = ["Web", "iOS", "Android", "Backend"];

const ENTRY = /^- \*\*([^*]+):\*\* (\S.*)$/;
const RELEASE = /^## (\d+\.\d+\.\d+)\s*$/;
const DATE = /^Released (\d{4}-\d{2}-\d{2})\s*$/;
const TAG_HELP = `start each line with - **Platform:** … (platforms: ${PLATFORMS.join(", ")})`;

function emptySections() {
	return Object.fromEntries(SECTIONS.map((s) => [s, []]));
}

function parseTags(raw) {
	const parts = raw
		.split(",")
		.map((p) => p.trim())
		.filter(Boolean);
	if (!parts.length) return null;
	const platforms = [];
	for (const part of parts) {
		if (!PLATFORMS.includes(part)) return null;
		if (!platforms.includes(part)) platforms.push(part);
	}
	return { platforms };
}

function finish(entry) {
	entry.text = entry.lines.join("\n").replace(ENTRY, "$2").trim();
}

function parseSections(lines, name, { preamble: allowPreamble = false, firstLine = 1 } = {}) {
	const sections = emptySections();
	const preamble = [];
	const errors = [];
	let section = null;
	let entry = null;

	lines.forEach((line, i) => {
		const where = `${name}:${firstLine + i}`;
		if (line.trim() === "") {
			entry = null;
			if (!section && preamble.length) preamble.push("");
			return;
		}
		const heading = line.match(/^### (.+)$/);
		if (heading) {
			section = SECTIONS.includes(heading[1].trim()) ? heading[1].trim() : null;
			if (!section) {
				errors.push(`${where}: sections are ${SECTIONS.map((s) => `### ${s}`).join(", ")}`);
			}
			entry = null;
			return;
		}
		if (line.startsWith("- ")) {
			if (!section) {
				errors.push(`${where}: put the line under ### New, ### Improvements or ### Fixes`);
				return;
			}
			const match = line.match(ENTRY);
			const tags = match && parseTags(match[1]);
			if (!tags) errors.push(`${where}: ${TAG_HELP}`);
			else sections[section].push((entry = { lines: [line], ...tags }));
			return;
		}
		if (/^\s+\S/.test(line) && entry) {
			entry.lines.push(line);
			return;
		}
		if (!section && allowPreamble) {
			preamble.push(line);
			return;
		}
		errors.push(`${where}: expected "### Section" or "- **Web:** …"`);
	});

	for (const s of SECTIONS) sections[s].forEach(finish);
	return { sections, preamble, errors };
}

export function parseChange(text, name) {
	const { sections, errors } = parseSections(text.split("\n"), name);
	if (!SECTIONS.some((s) => sections[s].length)) errors.push(`${name}: no entries`);
	return { sections, errors };
}

export function mergeSections(list) {
	const merged = emptySections();
	for (const sections of list) {
		for (const s of SECTIONS) merged[s].push(...sections[s]);
	}
	return merged;
}

export function formatSections(sections) {
	return SECTIONS.filter((s) => sections[s].length)
		.map((s) => `### ${s}\n\n${sections[s].map((e) => e.lines.join("\n")).join("\n")}\n`)
		.join("\n");
}

export function parseChangelog(text, name = "CHANGELOG.md") {
	const lines = text.split("\n");
	const starts = [];
	lines.forEach((line, i) => {
		const m = line.match(RELEASE);
		if (m) starts.push({ i, version: m[1] });
	});
	const errors = [];
	const releases = starts.map(({ i, version }, n) => {
		const end = n + 1 < starts.length ? starts[n + 1].i : lines.length;
		const parsed = parseSections(lines.slice(i + 1, end), name, {
			preamble: true,
			firstLine: i + 2,
		});
		errors.push(...parsed.errors);
		let date = null;
		const summary = [];
		for (const line of parsed.preamble) {
			const d = line.match(DATE);
			if (d && date === null) date = d[1];
			else summary.push(line);
		}
		return {
			version,
			date,
			summary: summary.join("\n").trim(),
			sections: parsed.sections,
		};
	});
	return { releases, errors };
}

export const releasedLine = (date) => `Released ${date}`;
