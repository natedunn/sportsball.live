import { createFileRoute } from "@tanstack/react-router";
import { RequireAuth } from "@/lib/auth/require-auth";
import { useQuery } from "@tanstack/react-query";
import { convexQuery, useConvexMutation } from "@convex-dev/react-query";
import { api } from "~api";
import { Button } from "@/components/ui/button";
import { useState } from "react";
import type { Id } from "@sportsball/backend/dataModel";
import { AdminPageShell } from "./-components/admin-page-shell";
import { SeasonConfigWarnings } from "./-components/season-config-warnings";

export const Route = createFileRoute("/_default/admin/")({
	component: () => (
		<RequireAuth admin>
			<AdminPage />
		</RequireAuth>
	),
});

const LEAGUES = ["nba", "wnba", "gleague"] as const;
type League = (typeof LEAGUES)[number];

const LEAGUE_LABELS: Record<League, string> = {
	nba: "NBA",
	wnba: "WNBA",
	gleague: "G-League",
};

const STEP_LABELS: Record<string, string> = {
	teams: "Teams",
	players: "Players",
	backfill: "Game Backfill",
	recalculate: "Recalculate Stats",
};

const STATUS_STYLES: Record<string, string> = {
	idle: "text-muted-foreground",
	running: "text-amber-600 dark:text-amber-400",
	cancelling: "text-orange-600 dark:text-orange-400",
	completed: "text-green-600 dark:text-green-400",
	failed: "text-red-600 dark:text-red-400",
};

function AdminPage() {
	return (
		<AdminPageShell
			activePage="bootstrap"
			title="Admin Dashboard"
			description="Bootstrap controls and data management."
		>
			<SeasonConfigWarnings />

			<div className="space-y-4">
				{LEAGUES.map((league) => (
					<LeagueCard key={league} league={league} />
				))}
			</div>

			<DataHealthCard />

			<ScoreAnomaliesCard />
		</AdminPageShell>
	);
}

function LeagueCard({ league }: { league: League }) {
	const [error, setError] = useState<string | null>(null);

	const { data: statuses } = useQuery(
		convexQuery(api.bootstrapAdmin.getAllBootstrapStatuses, {}),
	);

	const { data: counts } = useQuery(
		convexQuery(api.bootstrapAdmin.getDataCounts, { league }),
	);

	const startMutation = useConvexMutation(api.bootstrapAdmin.startBootstrap);
	const cancelMutation = useConvexMutation(api.bootstrapAdmin.cancelBootstrap);
	const resetMutation = useConvexMutation(api.bootstrapAdmin.resetBootstrap);

	const status = statuses?.[league];
	const isRunning = status?.status === "running";
	const isCancelling = status?.status === "cancelling";
	const isFailed = status?.status === "failed";
	const isBusy = isRunning || isCancelling;
	const isStuck = isFailed || isCancelling;

	const handleStart = async () => {
		setError(null);
		try {
			await startMutation({ league });
		} catch (err) {
			setError(err instanceof Error ? err.message : "Failed to start");
		}
	};

	const handleCancel = async () => {
		setError(null);
		try {
			await cancelMutation({ league });
		} catch (err) {
			setError(err instanceof Error ? err.message : "Failed to cancel");
		}
	};

	const handleReset = async () => {
		setError(null);
		try {
			await resetMutation({ league });
		} catch (err) {
			setError(err instanceof Error ? err.message : "Failed to reset");
		}
	};

	return (
		<div className="rounded-xl border border-border bg-card p-6">
			<div className="flex items-start justify-between">
				<div>
					<h2 className="text-xl font-semibold">{LEAGUE_LABELS[league]}</h2>
					{counts && (
						<p className="mt-1 text-sm text-muted-foreground">
							{counts.teams} teams &middot; {counts.players} players &middot;{" "}
							{counts.games} games
							{counts.season && (
								<span className="ml-2 text-xs">({counts.season})</span>
							)}
						</p>
					)}
				</div>

				<div className="flex gap-2">
					{isStuck && !isRunning && (
						<Button variant="outline" size="sm" onClick={handleReset}>
							Reset
						</Button>
					)}
					{isBusy ? (
						<Button
							variant="destructive"
							size="sm"
							onClick={handleCancel}
							disabled={isCancelling}
						>
							{isCancelling ? "Cancelling..." : "Cancel"}
						</Button>
					) : (
						<Button size="sm" onClick={handleStart}>
							Start Bootstrap
						</Button>
					)}
				</div>
			</div>

			{status && status.status !== "idle" && (
				<div className="mt-4 rounded-lg border border-border/50 bg-muted/50 px-4 py-3">
					<div className="flex items-center gap-2">
						{isRunning && (
							<span className="relative flex h-2.5 w-2.5">
								<span className="absolute inline-flex h-full w-full animate-ping rounded-full bg-amber-400 opacity-75" />
								<span className="relative inline-flex h-2.5 w-2.5 rounded-full bg-amber-500" />
							</span>
						)}
						<span
							className={`text-sm font-medium capitalize ${STATUS_STYLES[status.status] ?? ""}`}
						>
							{status.status}
						</span>
						{status.currentStep && (
							<span className="text-sm text-muted-foreground">
								&mdash; {STEP_LABELS[status.currentStep] ?? status.currentStep}
							</span>
						)}
					</div>

					{status.progress && (
						<p className="mt-1 text-sm text-muted-foreground">
							{status.progress}
						</p>
					)}

					{status.error && (
						<p className="mt-1 text-sm text-red-600 dark:text-red-400">
							{status.error}
						</p>
					)}

					{status.startedAt && (
						<p className="mt-2 text-xs text-muted-foreground">
							Started: {new Date(status.startedAt).toLocaleString()}
							{status.completedAt && (
								<>
									{" "}
									&middot; Finished:{" "}
									{new Date(status.completedAt).toLocaleString()}
								</>
							)}
						</p>
					)}
				</div>
			)}

			{error && (
				<p className="mt-2 text-sm text-red-600 dark:text-red-400">{error}</p>
			)}
		</div>
	);
}

const HEALTH_STATUS_STYLES: Record<string, string> = {
	ok: "text-green-600 dark:text-green-400",
	repaired: "text-amber-600 dark:text-amber-400",
	failing: "text-red-600 dark:text-red-400",
	skipped: "text-muted-foreground",
};

// Latest daily data health check (src/convex/health.ts)
function DataHealthCard() {
	const [error, setError] = useState<string | null>(null);
	const [requested, setRequested] = useState(false);
	const { data: latest } = useQuery(convexQuery(api.health.getLatest, {}));
	const requestMutation = useConvexMutation(api.health.requestHealthCheck);

	const handleRun = async () => {
		setError(null);
		try {
			await requestMutation({});
			setRequested(true);
		} catch (err) {
			setError(err instanceof Error ? err.message : "Failed to start the health check");
		}
	};

	return (
		<div className="rounded-xl border border-border bg-card p-6">
			<div className="flex items-center justify-between gap-4">
				<div>
					<h2 className="text-xl font-semibold">Data Health</h2>
					<p className="mt-1 text-sm text-muted-foreground">
						{latest
							? `Last checked ${new Date(latest.ranAt).toLocaleString()}: ${latest.failing} failing, ${latest.repaired} repaired.`
							: "No health check has run yet. It runs daily at 19:30 UTC."}
					</p>
				</div>
				<Button variant="outline" size="sm" onClick={handleRun} disabled={requested}>
					{requested ? "Running..." : "Run Now"}
				</Button>
			</div>

			{error && <p className="mt-3 text-sm text-red-600 dark:text-red-400">{error}</p>}

			{latest && (
				<ul className="mt-4 space-y-2">
					{latest.results.map((result) => (
						<li
							key={`${result.league ?? "all"}:${result.check}`}
							className="rounded-md border border-border/60 bg-muted/30 px-3 py-2 text-sm"
						>
							<div className="flex items-start justify-between gap-4">
								<p>
									<span className="font-medium">
										{result.league ? `${LEAGUE_LABELS[result.league]} · ` : ""}
										{result.check}
									</span>
									<span className="text-muted-foreground"> &mdash; {result.message}</span>
								</p>
								<span className={`shrink-0 font-medium ${HEALTH_STATUS_STYLES[result.status]}`}>
									{result.status}
								</span>
							</div>
							{result.details && result.details.length > 0 && (
								<ul className="mt-1 list-disc pl-5 text-xs text-muted-foreground">
									{result.details.slice(0, 10).map((detail) => (
										<li key={detail}>{detail}</li>
									))}
									{result.details.length > 10 && <li>…and {result.details.length - 10} more</li>}
								</ul>
							)}
						</li>
					))}
				</ul>
			)}
		</div>
	);
}

function ScoreAnomaliesCard() {
	const [error, setError] = useState<string | null>(null);
	const [resyncingId, setResyncingId] = useState<string | null>(null);
	const [isScanning, setIsScanning] = useState(false);
	const [isClearing, setIsClearing] = useState(false);
	const [notice, setNotice] = useState<string | null>(null);

	const { data: anomalies } = useQuery(
		convexQuery(api.bootstrapAdmin.getRecentScoreAnomalies, {
			limit: 40,
		}),
	);
	const { data: derived } = useQuery(
		convexQuery(api.bootstrapAdmin.getDerivedScoreAnomalies, {
			limit: 40,
		}),
	);

	const resyncMutation = useConvexMutation(api.bootstrapAdmin.resyncScoreAnomaly);
	const resyncLeagueGameMutation = useConvexMutation(api.bootstrapAdmin.resyncLeagueGame);
	const backfillMutation = useConvexMutation(api.bootstrapAdmin.backfillScoreAnomalies);
	const clearPreGameMutation = useConvexMutation(
		api.bootstrapAdmin.startPreGameScoreAnomalyCleanup,
	);

	const handleResync = async (anomalyId: Id<"scoreAnomaly">) => {
		setError(null);
		setResyncingId(anomalyId);
		try {
			await resyncMutation({ anomalyId });
		} catch (err) {
			setError(err instanceof Error ? err.message : "Failed to queue re-sync");
		} finally {
			setResyncingId(null);
		}
	};

	const handleResyncDerived = async (league: League, espnGameId: string) => {
		setError(null);
		const key = `${league}:${espnGameId}`;
		setResyncingId(key);
		try {
			await resyncLeagueGameMutation({ league, espnGameId });
		} catch (err) {
			setError(err instanceof Error ? err.message : "Failed to queue re-sync");
		} finally {
			setResyncingId(null);
		}
	};

	const handleScan = async () => {
		setError(null);
		setIsScanning(true);
		try {
			await backfillMutation({});
		} catch (err) {
			setError(err instanceof Error ? err.message : "Failed to scan");
		} finally {
			setIsScanning(false);
		}
	};

	const handleClearPreGame = async () => {
		if (
			!window.confirm(
				"Delete pre-game score anomalies (missing scores logged before tipoff)?",
			)
		) {
			return;
		}
		setError(null);
		setNotice(null);
		setIsClearing(true);
		try {
			await clearPreGameMutation({});
			setNotice("Cleanup started. It runs in batches; check the Convex logs for totals.");
		} catch (err) {
			setError(err instanceof Error ? err.message : "Failed to start cleanup");
		} finally {
			setIsClearing(false);
		}
	};

	return (
		<div className="rounded-xl border border-border bg-card p-6">
			<div className="flex items-center justify-between gap-4">
				<div>
					<h2 className="text-xl font-semibold">Score Anomalies</h2>
					<p className="mt-1 text-sm text-muted-foreground">
						Recent score integrity issues detected by sync guards.
					</p>
				</div>
				<div className="flex shrink-0 gap-2">
					<Button
						variant="outline"
						size="sm"
						onClick={handleClearPreGame}
						disabled={isClearing}
					>
						{isClearing ? "Starting..." : "Clear Pre-game Noise"}
					</Button>
					<Button variant="outline" size="sm" onClick={handleScan} disabled={isScanning}>
						{isScanning ? "Scanning..." : "Scan Existing Scores"}
					</Button>
				</div>
			</div>

			{!anomalies || anomalies.length === 0 ? (
				<div className="mt-4 space-y-3">
					<p className="text-sm text-muted-foreground">
						No logged anomalies yet.
					</p>
					{derived && derived.length > 0 && (
						<div className="space-y-2">
							<p className="text-xs font-medium text-muted-foreground">Derived suspicious scores</p>
							{derived.map((d) => {
								const key = `${d.league}:${d.espnGameId}`;
								return (
									<div key={key} className="rounded-md border border-border/60 bg-muted/30 px-3 py-2">
										<div className="flex items-start justify-between gap-4">
											<div>
												<p className="text-sm font-medium">
													{LEAGUE_LABELS[d.league]} &middot; Game {d.espnGameId}
												</p>
												<p className="text-xs text-muted-foreground">
													{d.eventStatus} &middot; score {d.awayScore ?? "?"}-{d.homeScore ?? "?"}
												</p>
											</div>
											<Button
												variant="outline"
												size="sm"
												onClick={() => handleResyncDerived(d.league, d.espnGameId)}
												disabled={resyncingId === key}
											>
												{resyncingId === key ? "Re-syncing..." : "Re-sync"}
											</Button>
										</div>
									</div>
								);
							})}
						</div>
					)}
				</div>
			) : (
				<div className="mt-4 space-y-2">
					{anomalies.map((a) => (
						<div
							key={a._id}
							className="rounded-md border border-border/60 bg-muted/30 px-3 py-2"
						>
							<div className="flex items-start justify-between gap-4">
								<div className="min-w-0">
									<p className="text-sm font-medium">
										{LEAGUE_LABELS[a.league]} &middot; Game {a.espnGameId}
									</p>
									<p className="truncate text-xs text-muted-foreground">
										{a.anomalyType} &middot; {a.source}
									</p>
									{a.message && (
										<p className="mt-1 text-xs text-muted-foreground">
											{a.message}
										</p>
									)}
									<p className="mt-1 text-xs text-muted-foreground">
										Last seen: {new Date(a.lastSeenAt).toLocaleString()} &middot; Count: {a.occurrenceCount}
										{a.lastResyncedAt && (
											<> &middot; Re-sync: {new Date(a.lastResyncedAt).toLocaleString()}</>
										)}
									</p>
								</div>
								<Button
									variant="outline"
									size="sm"
									onClick={() => handleResync(a._id)}
									disabled={resyncingId === a._id}
								>
									{resyncingId === a._id ? "Re-syncing..." : "Re-sync"}
								</Button>
							</div>
						</div>
					))}
				</div>
			)}

			{notice && (
				<p className="mt-2 text-sm text-muted-foreground">{notice}</p>
			)}
			{error && (
				<p className="mt-2 text-sm text-red-600 dark:text-red-400">{error}</p>
			)}
		</div>
	);
}
