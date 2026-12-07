#!/usr/bin/env node
// Cut a release: `pnpm release 1.14.0` (add `--push` to push it and open the
// release pull request). See docs/release.md.

import { execFileSync } from "node:child_process";
import { readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { releasedLine } from "./changelog.mjs";
import { changeFiles, collect } from "./changes.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const run = (cmd, ...args) => execFileSync(cmd, args, { cwd: root, encoding: "utf8" }).trim();
const git = (...args) => run("git", ...args);
const fail = (message) => {
	console.error(`release: ${message}`);
	process.exit(1);
};

const args = process.argv.slice(2);
const version = args.find((a) => !a.startsWith("--"));
const push = args.includes("--push");
const hotfix = args.includes("--hotfix");
if (!version || !/^\d+\.\d+\.\d+$/.test(version)) {
	fail("give the new version, e.g. pnpm release 1.14.0");
}

if (git("status", "--porcelain")) {
	fail("the working tree has changes; commit them first");
}
const branch = git("rev-parse", "--abbrev-ref", "HEAD");
const base = hotfix ? "main" : "staging";
if (hotfix && ["main", "staging", "HEAD"].includes(branch)) {
	fail("run a hotfix release on its own branch off main");
}
const target = hotfix ? branch : "staging";
git("fetch", "--quiet", "origin", base, "--tags");
if (hotfix) {
	if (git("merge-base", "HEAD", `origin/${base}`) !== git("rev-parse", `origin/${base}`)) {
		fail("this branch isn't up to date with origin/main; rebase it first");
	}
} else if (git("rev-parse", "HEAD") !== git("rev-parse", "origin/staging")) {
	fail(
		"this checkout isn't exactly origin/staging; pull staging, or start a branch from origin/staging (or pass --hotfix on a hotfix branch)",
	);
}
if (git("tag", "--list", `v${version}`)) fail(`v${version} already exists`);

const pkgPath = join(root, "package.json");
const pkg = JSON.parse(readFileSync(pkgPath, "utf8"));
const parts = (v) => v.split(".").map(Number);
const newer = (a, b) => {
	for (let i = 0; i < 3; i++) if (a[i] !== b[i]) return a[i] > b[i];
	return false;
};
if (!newer(parts(version), parts(pkg.version))) {
	fail(`${version} isn't newer than the current ${pkg.version}`);
}

const files = changeFiles();
const { body, errors } = collect(files);
if (errors.length) fail(`fix changes/ first:\n  ${errors.join("\n  ")}`);
if (!body) fail("changes/ has nothing to release; add what changed first");

const today = new Date().toLocaleDateString("en-CA");
const changelogPath = join(root, "CHANGELOG.md");
const changelog = readFileSync(changelogPath, "utf8");
const first = changelog.search(/^## /m);
const section = `## ${version}\n\n${releasedLine(today)}\n\n${body}`;
writeFileSync(
	changelogPath,
	first === -1
		? `${changelog.trimEnd()}\n\n${section}`
		: `${changelog.slice(0, first)}${section}\n${changelog.slice(first)}`,
);
for (const file of files) rmSync(file);
pkg.version = version;
writeFileSync(pkgPath, `${JSON.stringify(pkg, null, "\t")}\n`);

git("add", "CHANGELOG.md", "package.json", "changes");
git("commit", "-m", `Release ${version}`);
console.log(`Committed "Release ${version}" (for ${target}).`);

const title = `Release ${version}`;
const notes = body.trim();
const checklist = [
	"Before merging:",
	"",
	"- [ ] If this release changes league-table schemas, run `pnpm staging:refresh` to rehearse on real league data",
	"- [ ] Checked the changes above on https://staging.sportsball.live and on the iPhone (`pnpm apple:phone`, Backend → Staging)",
	`- [ ] Merge with a **merge commit**, not a squash: production deploys from it and release.yml tags v${version}`,
	"- [ ] After production deploys, upload TestFlight from `origin/main` (`pnpm apple:testflight`)",
].join("\n");

if (push) {
	git("push", "origin", `HEAD:refs/heads/${target}`);
	const url = run(
		"gh",
		"pr",
		"create",
		"--base",
		"main",
		"--head",
		target,
		"--title",
		title,
		"--body",
		`${notes}\n\n${checklist}`,
	);
	console.log(`Opened ${url}`);
	console.log("Next: verify staging web + iPhone, then merge (merge commit).");
} else {
	console.log("Push when ready:");
	console.log(
		`  git push origin HEAD:${target} && gh pr create --base main --head ${target} --title "${title}"`,
	);
}
