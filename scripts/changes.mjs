#!/usr/bin/env node
// Unreleased changes, one file per pull request in changes/ (changes/README.md
// has the format). `pnpm release` folds them into CHANGELOG.md.
//
//   node scripts/changes.mjs check <file>...   CI: are these files well formed?
//   node scripts/changes.mjs                   print what the next release has

import { readdirSync, readFileSync } from "node:fs";
import { basename, dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { formatSections, mergeSections, parseChange } from "./changelog.mjs";

export const root = join(dirname(fileURLToPath(import.meta.url)), "..");
export const changesDir = join(root, "changes");

export function changeFiles() {
	let names = [];
	try {
		names = readdirSync(changesDir);
	} catch {
		return [];
	}
	return names
		.filter((n) => n.endsWith(".md") && n !== "README.md")
		.sort()
		.map((n) => join(changesDir, n));
}

export function collect(files = changeFiles()) {
	const errors = [];
	const parsed = files.map((file) => {
		const result = parseChange(readFileSync(file, "utf8"), basename(file));
		errors.push(...result.errors);
		return result.sections;
	});
	return { body: formatSections(mergeSections(parsed)), errors };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
	const [command, ...files] = process.argv.slice(2);
	if (command === "check") {
		const { errors } = collect(files);
		for (const e of errors) console.error(`::error::${e}`);
		process.exit(errors.length ? 1 : 0);
	}
	const { body, errors } = collect();
	for (const e of errors) console.error(e);
	console.log(body || "No unreleased changes.");
	process.exit(errors.length ? 1 : 0);
}
