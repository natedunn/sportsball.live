# Release notes fragments

Every pull request into `staging` adds one file here (named after the branch,
e.g. `changes/ios-scoreboard.md`), unless the PR carries the `skip-changelog`
label (tooling, docs, tests, refactors).

Write lines for people using Sportsball, not for developers:

```md
### New

- **Web, iOS:** Live playoff series records show on every postseason game card.

### Improvements

- **Web:** Faster scoreboard switching between dates.

### Fixes

- **iOS:** Injury status badges now update when a player is cleared before tip-off.
```

- Sections: `### New`, `### Improvements`, `### Fixes`.
- Tags: one or more platforms (`Web`, `iOS`, `Android`, `Backend`), comma-separated.
- Never edit `CHANGELOG.md` by hand: `pnpm release <semver>` folds every file
  here into `CHANGELOG.md` and deletes the fragments.
