import { createFileRoute, useNavigate } from "@tanstack/react-router";
import { useState, useEffect, useRef } from "react";
import { useQuery, useSuspenseQuery } from "@tanstack/react-query";
import { useAuthActions } from "@convex-dev/auth/react";
import { useSignInWithApple } from "@convex-dev/auth/methods/apple/react";
import { useSignInWithGoogle } from "@convex-dev/auth/methods/google/react";
import { useConvex } from "convex/react";
import { convexQuery } from "@convex-dev/react-query";
import { useConvexMutation } from "@convex-dev/react-query";
import { api } from "~api";
import { Sun, Moon, Monitor, Check, Palette, User, Shield, Trash2 } from "lucide-react";
import { ConvexError } from "convex/values";
import { Card } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { SectionTitle } from "@/components/ui/section-title";
import { FavoritesSection } from "@/components/favorites/favorites-section";
import { RequireAuth } from "@/lib/auth/require-auth";
import { cn } from "@/lib/utils";

export const Route = createFileRoute("/_default/settings")({
	component: () => (
		<RequireAuth>
			<SettingsPage />
		</RequireAuth>
	),
});

type Theme = "light" | "dark" | "system";

function ThemeOption({
	theme,
	currentTheme,
	onSelect,
	icon: Icon,
	label,
	description,
}: {
	theme: Theme;
	currentTheme: Theme;
	onSelect: (theme: Theme) => void;
	icon: React.ComponentType<{ className?: string }>;
	label: string;
	description: string;
}) {
	const isSelected = currentTheme === theme;

	return (
		<button
			type="button"
			onClick={() => onSelect(theme)}
			className={cn(
				"relative flex flex-col items-center gap-3 rounded-xl border-2 p-4 transition-all",
				"focus:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2",
				isSelected
					? "border-primary bg-primary/5 hover:border-primary"
					: "border-border bg-card hover:border-muted-foreground",
			)}
			aria-pressed={isSelected}
		>
			{isSelected && (
				<div className="absolute right-2 top-2">
					<Check className="size-4 text-primary" />
				</div>
			)}
			<div
				className={cn(
					"flex size-12 items-center justify-center rounded-full",
					isSelected ? "bg-primary/10 text-primary" : "bg-muted text-muted-foreground",
				)}
			>
				<Icon className="size-6" />
			</div>
			<div className="text-center">
				<div className="font-medium">{label}</div>
				<div className="text-xs text-muted-foreground">{description}</div>
			</div>
		</button>
	);
}

function ThemeSelector() {
	const [theme, setTheme] = useState<Theme>("system");

	useEffect(() => {
		const stored = localStorage.getItem("theme") as Theme | null;
		if (stored === "light" || stored === "dark") {
			setTheme(stored);
		} else {
			setTheme("system");
		}
	}, []);

	const handleThemeChange = (newTheme: Theme) => {
		setTheme(newTheme);

		if (newTheme === "system") {
			localStorage.removeItem("theme");
			const prefersDark = window.matchMedia("(prefers-color-scheme: dark)").matches;
			document.documentElement.classList.toggle("dark", prefersDark);
		} else {
			localStorage.setItem("theme", newTheme);
			document.documentElement.classList.toggle("dark", newTheme === "dark");
		}
	};

	return (
		<section aria-labelledby="theme-heading">
			<div className="mb-4">
				<SectionTitle id="theme-heading" icon={Palette}>Appearance</SectionTitle>
			</div>
			<Card classNames={{ inner: "p-4 flex-col" }}>
				<p className="mb-4 text-sm text-muted-foreground">
					Choose how Sportsball looks to you. Select a single theme, or sync with your
					system settings.
				</p>
				<div className="grid grid-cols-3 gap-3">
					<ThemeOption
						theme="light"
						currentTheme={theme}
						onSelect={handleThemeChange}
						icon={Sun}
						label="Light"
						description="Always light"
					/>
					<ThemeOption
						theme="dark"
						currentTheme={theme}
						onSelect={handleThemeChange}
						icon={Moon}
						label="Dark"
						description="Always dark"
					/>
					<ThemeOption
						theme="system"
						currentTheme={theme}
						onSelect={handleThemeChange}
						icon={Monitor}
						label="System"
						description="Sync with OS"
					/>
				</div>
			</Card>
		</section>
	);
}

function ProfileForm() {
	const { data: user } = useSuspenseQuery(convexQuery(api.auth.getCurrentUser, {}));
	const convex = useConvex();
	const updateProfile = useConvexMutation(api.auth.updateProfile);
	const [name, setName] = useState(user?.name || "");
	const [username, setUsername] = useState(user?.username || "");
	const [saving, setSaving] = useState(false);
	const [saved, setSaved] = useState(false);
	const [error, setError] = useState<string | null>(null);
	const [usernameStatus, setUsernameStatus] = useState<"idle" | "checking" | "available" | "taken">("idle");

	// Reset fields when user changes
	useEffect(() => {
		if (user?.name) setName(user.name);
		if (user?.username) setUsername(user.username);
	}, [user]);

	// Check username availability with debounce
	useEffect(() => {
		const currentUsername = user?.username || "";
		if (!username.trim() || username === currentUsername) {
			setUsernameStatus("idle");
			return;
		}

		// Basic validation
		if (username.length < 3) {
			setUsernameStatus("idle");
			return;
		}

		setUsernameStatus("checking");
		const timer = setTimeout(async () => {
			try {
				const available = await convex.query(api.auth.isUsernameAvailable, { username });
				setUsernameStatus(available ? "available" : "taken");
			} catch {
				setUsernameStatus("idle");
			}
		}, 500);

		return () => clearTimeout(timer);
	}, [username, user, convex]);

	const handleSubmit = async (e: React.FormEvent) => {
		e.preventDefault();
		setError(null);

		const nameChanged = name.trim() !== (user?.name || "");
		const trimmedUsername = username.trim();
		const usernameChanged = trimmedUsername !== (user?.username || "");

		if (!nameChanged && !usernameChanged) return;
		if (usernameChanged && trimmedUsername.length < 3) {
			setError("Username must be at least 3 characters");
			return;
		}
		if (usernameChanged && usernameStatus === "taken") {
			setError("Username is already taken");
			return;
		}

		setSaving(true);
		setSaved(false);
		try {
			const updates: { name?: string; username?: string } = {};
			if (nameChanged) updates.name = name.trim();
			if (usernameChanged && trimmedUsername) updates.username = trimmedUsername.toLowerCase();

			await updateProfile(updates);
			setSaved(true);
			setUsernameStatus("idle");
			setTimeout(() => setSaved(false), 2000);
		} catch (err: any) {
			console.error("Failed to update profile:", err);
			setError(typeof err?.data === "string" ? err.data : "Failed to update profile");
		} finally {
			setSaving(false);
		}
	};

	const nameChanged = name.trim() !== (user?.name || "");
	const trimmedUsername = username.trim();
	const usernameChanged = trimmedUsername !== (user?.username || "");
	const hasChanges = nameChanged || usernameChanged;
	const canSave =
		hasChanges &&
		(!usernameChanged || trimmedUsername.length >= 3) &&
		usernameStatus !== "taken" &&
		usernameStatus !== "checking";

	return (
		<section aria-labelledby="profile-heading">
			<div className="mb-4">
				<SectionTitle id="profile-heading" icon={User}>Profile</SectionTitle>
			</div>
			<Card classNames={{ inner: "p-4 flex-col" }}>
				<form onSubmit={handleSubmit} className="space-y-4">
					<div className="space-y-2">
						<label htmlFor="username" className="text-sm font-medium">
							Username
						</label>
						<div className="relative">
							<span className="absolute left-3 top-1/2 -translate-y-1/2 text-muted-foreground">@</span>
							<input
								id="username"
								type="text"
								value={username}
								onChange={(e) => setUsername(e.target.value.toLowerCase().replace(/[^a-z0-9_]/g, ""))}
								className={cn(
									"w-full rounded-lg border bg-background py-2 pl-8 pr-3 text-sm focus:outline-none focus:ring-2 focus:ring-ring",
									usernameStatus === "taken" && "border-destructive",
									usernameStatus === "available" && "border-green-500",
								)}
								placeholder="username"
								minLength={3}
								maxLength={30}
							/>
						</div>
						<p className="text-xs text-muted-foreground">
							{usernameStatus === "checking" && "Checking availability..."}
							{usernameStatus === "available" && (
								<span className="text-green-600 dark:text-green-400">Username is available</span>
							)}
							{usernameStatus === "taken" && (
								<span className="text-destructive">Username is already taken</span>
							)}
							{usernameStatus === "idle" && "3-30 characters, letters, numbers, and underscores only"}
						</p>
					</div>

					<div className="space-y-2">
						<label htmlFor="name" className="text-sm font-medium">
							Display Name
						</label>
						<input
							id="name"
							type="text"
							value={name}
							onChange={(e) => setName(e.target.value)}
							className="w-full rounded-lg border border-input bg-background px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-ring"
							placeholder="Your name"
						/>
					</div>

					<div className="space-y-2">
						<label htmlFor="email" className="text-sm font-medium">
							Email
						</label>
						<input
							id="email"
							type="email"
							value={user?.email || ""}
							disabled
							className="w-full rounded-lg border border-input bg-muted px-3 py-2 text-sm text-muted-foreground"
						/>
						<p className="text-xs text-muted-foreground">
							Email is managed by your sign-in provider
						</p>
					</div>

					{error && (
						<p className="text-sm text-destructive">{error}</p>
					)}

					<div className="flex items-center gap-3">
						<Button type="submit" disabled={saving || !canSave} size="sm">
							{saving ? "Saving..." : saved ? "Saved!" : "Save changes"}
						</Button>
						{saved && (
							<span className="flex items-center gap-1 text-sm text-green-600 dark:text-green-400">
								<Check className="size-4" />
								Profile updated
							</span>
						)}
					</div>
				</form>
			</Card>
		</section>
	);
}

function SignInMethodsSection() {
	const { data: methods } = useQuery(convexQuery(api.signInMethods.mine, {}));
	const disconnect = useConvexMutation(api.signInMethods.disconnect);
	const { signIn: connectApple } = useSignInWithApple({
		startSignInWithApple: api.signInMethods.startConnectWithApple,
		completeSignInWithApple: api.signInMethods.completeConnectWithApple,
	});
	const { signIn: connectGoogle } = useSignInWithGoogle({
		startSignInWithGoogle: api.signInMethods.startConnectWithGoogle,
		completeSignInWithGoogle: api.signInMethods.completeConnectWithGoogle,
	});
	const [busy, setBusy] = useState<string | null>(null);
	const [error, setError] = useState<string | null>(null);

	if (!methods) return null;

	const rows = [
		{
			key: "apple" as const,
			label: "Apple",
			info: methods.apple,
			connect: connectApple,
		},
		{
			key: "google" as const,
			label: "Google",
			info: methods.google,
			connect: connectGoogle,
		},
	];

	const handleConnect = async (
		key: "apple" | "google",
		connect: typeof connectApple | typeof connectGoogle,
	) => {
		setError(null);
		setBusy(key);
		try {
			const res = await connect();
			if (res.status === "error") {
				setError(`Couldn't connect ${key === "apple" ? "Apple" : "Google"}. Please try again.`);
			}
		} catch (err) {
			setError(
				err instanceof ConvexError && typeof err.data === "string"
					? err.data
					: "Couldn't connect account.",
			);
		} finally {
			setBusy(null);
		}
	};

	const handleDisconnect = async (provider: "apple" | "google") => {
		setError(null);
		setBusy(provider);
		try {
			await disconnect({ provider });
		} catch (err) {
			setError(
				err instanceof ConvexError && typeof err.data === "string"
					? err.data
					: "Couldn't disconnect account.",
			);
		} finally {
			setBusy(null);
		}
	};

	return (
		<section aria-labelledby="security-heading">
			<div className="mb-4">
				<SectionTitle id="security-heading" icon={Shield}>Sign-in Methods</SectionTitle>
			</div>
			<Card classNames={{ inner: "p-4 flex-col space-y-3" }}>
				{rows.map(({ key, label, info, connect }) => {
					const connected = info.accounts.length > 0;
					const primaryEmail = info.accounts[0]?.email;
					const canDisconnect = connected && methods.total > 1;
					return (
						<div
							key={key}
							className="flex items-center justify-between gap-4 border-b border-border pb-3 last:border-b-0 last:pb-0"
						>
							<div>
								<div className="text-sm font-medium">{label}</div>
								<div className="text-xs text-muted-foreground">
									{connected
										? primaryEmail || "Connected"
										: info.enabled
											? "Not connected"
											: "Unavailable on this environment"}
								</div>
							</div>
							{connected ? (
								<Button
									size="sm"
									variant="outline"
									disabled={!canDisconnect || busy !== null}
									onClick={() => handleDisconnect(key)}
									title={
										canDisconnect
											? undefined
											: "Connect another sign-in method before disconnecting your last one"
									}
								>
									{busy === key ? "Removing..." : "Disconnect"}
								</Button>
							) : (
								<Button
									size="sm"
									variant="outline"
									disabled={!info.enabled || busy !== null}
									onClick={() => handleConnect(key, connect)}
								>
									{busy === key ? "Connecting..." : "Connect"}
								</Button>
							)}
						</div>
					);
				})}
				{error && <p className="text-sm text-destructive">{error}</p>}
			</Card>
		</section>
	);
}

function DeleteAccountSection() {
	const { data: status } = useQuery(convexQuery(api.account.deletionStatus, {}));
	const deleteAccount = useConvexMutation(api.account.deleteAccount);
	const startAppleRevoke = useConvexMutation(api.account.startAppleRevoke);
	const { signOut } = useAuthActions();
	const navigate = useNavigate();
	const [confirmation, setConfirmation] = useState("");
	const [busy, setBusy] = useState(false);
	const [error, setError] = useState<string | null>(null);
	const autoRan = useRef(false);

	// Finish deletion automatically when returning from Apple revocation confirmation.
	useEffect(() => {
		if (autoRan.current || !status) return;
		const params = new URLSearchParams(window.location.search);
		const appleRevoked = params.get("appleRevoked");
		if (!appleRevoked) return;
		autoRan.current = true;

		const cleanUrl = new URL(window.location.href);
		cleanUrl.searchParams.delete("appleRevoked");
		window.history.replaceState({}, "", cleanUrl.toString());

		if (appleRevoked !== "1") {
			setError("Apple confirmation didn't complete. Please try again.");
			return;
		}
		setBusy(true);
		deleteAccount({ confirmation: status.confirmation })
			.then(async () => {
				await signOut();
				navigate({ to: "/", replace: true });
			})
			.catch((err) => {
				setError(
					err instanceof ConvexError && typeof err.data === "string"
						? err.data
						: "Couldn't delete account.",
				);
				setBusy(false);
			});
	}, [status, deleteAccount, signOut, navigate]);

	if (!status) return null;

	const matches = confirmation.trim().toLowerCase() === status.confirmation;

	const handleDelete = async (e: React.FormEvent) => {
		e.preventDefault();
		if (!matches) return;
		setError(null);
		setBusy(true);
		try {
			if (status.needsApple) {
				const redirectTo = `${window.location.origin}/settings`;
				const url = await startAppleRevoke({ redirectTo, confirmation });
				window.location.href = url;
				return;
			}
			await deleteAccount({ confirmation });
			await signOut();
			navigate({ to: "/", replace: true });
		} catch (err) {
			if (err instanceof ConvexError && err.data === "SIGN_IN_AGAIN") {
				setError("Please sign out and sign back in, then try deleting your account again.");
			} else if (err instanceof ConvexError && typeof err.data === "string") {
				setError(err.data);
			} else {
				setError("Couldn't delete account. Please try again.");
			}
			setBusy(false);
		}
	};

	return (
		<section aria-labelledby="delete-account-heading">
			<div className="mb-4">
				<SectionTitle id="delete-account-heading" icon={Trash2}>Delete Account</SectionTitle>
			</div>
			<Card classNames={{ inner: "p-4 flex-col space-y-4 border-destructive/30" }}>
				<p className="text-sm text-muted-foreground">
					Permanently delete your Sportsball profile, saved favorites, and connected
					sign-in methods. This cannot be undone.
					{status.needsApple
						? " Because Apple is connected, you'll briefly confirm with Apple to revoke access."
						: ""}
				</p>
				<form onSubmit={handleDelete} className="space-y-3">
					<div className="space-y-1.5">
						<label htmlFor="delete-confirmation" className="text-xs font-medium text-muted-foreground">
							Type <span className="font-mono text-foreground">{status.confirmation}</span> to confirm
						</label>
						<input
							id="delete-confirmation"
							type="text"
							value={confirmation}
							onChange={(e) => setConfirmation(e.target.value)}
							placeholder={status.confirmation}
							className="w-full rounded-lg border border-input bg-background px-3 py-2 text-sm focus:outline-none focus:ring-2 focus:ring-ring"
						/>
					</div>
					{error && <p className="text-sm text-destructive">{error}</p>}
					<Button type="submit" variant="destructive" size="sm" disabled={!matches || busy}>
						{busy
							? status.needsApple
								? "Redirecting to Apple..."
								: "Deleting..."
							: status.needsApple
								? "Confirm with Apple & Delete Account"
								: "Delete Account"}
					</Button>
				</form>
			</Card>
		</section>
	);
}

function SettingsPage() {
	return (
		<div className="container py-8">
			<div className="mx-auto max-w-2xl">
				<div className="mb-8">
					<h1 className="text-2xl font-bold">Settings</h1>
					<p className="text-muted-foreground">
						Manage your account preferences and personalization
					</p>
				</div>

				<div className="space-y-8">
					<ThemeSelector />
					<FavoritesSection />
					<ProfileForm />
					<SignInMethodsSection />
					<DeleteAccountSection />
				</div>
			</div>
		</div>
	);
}
