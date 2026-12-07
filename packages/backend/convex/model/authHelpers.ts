import { ConvexError } from "convex/values";
import { components } from "../_generated/api";
import type { Id } from "../_generated/dataModel";
import type { MutationCtx, QueryCtx } from "../_generated/server";

export type OAuthProvider = "apple" | "google";

export type OAuthProfile = {
	id: string;
	email?: string;
	emailVerified: boolean;
	name?: string;
	picture?: string;
};

export const PROVIDER_LABELS: Record<OAuthProvider, string> = {
	apple: "Apple",
	google: "Google",
};

export const LINK_TTL_MS = 10 * 60 * 1000;
export const RECENT_SIGN_IN_MS = 15 * 60 * 1000;
const RELAY_DOMAIN = "@privaterelay.appleid.com";

export function allowedRedirectOrigins(): string[] {
	return (process.env.SITE_URL ?? "http://localhost:3000")
		.split(",")
		.map((origin) => origin.trim())
		.filter(Boolean);
}

export function providerEnabled(provider: OAuthProvider): boolean {
	if (provider === "google") {
		const id = process.env.AUTH_GOOGLE_CLIENT_ID?.trim();
		const secret = process.env.AUTH_GOOGLE_CLIENT_SECRET?.trim();
		return Boolean(id && id !== "unset" && secret && secret !== "unset");
	}
	const id = process.env.AUTH_APPLE_CLIENT_ID?.trim();
	const team = process.env.AUTH_APPLE_TEAM_ID?.trim();
	const keyId = process.env.AUTH_APPLE_KEY_ID?.trim();
	const key = process.env.AUTH_APPLE_PRIVATE_KEY?.trim();
	return Boolean(
		id &&
			id !== "unset" &&
			team &&
			team !== "unset" &&
			keyId &&
			keyId !== "unset" &&
			key &&
			key !== "unset",
	);
}

export function nativeAudiences(provider: OAuthProvider): string[] {
	const raw =
		provider === "apple"
			? process.env.AUTH_APPLE_APP_IDS
			: process.env.AUTH_GOOGLE_IOS_CLIENT_IDS;
	return (raw ?? "")
		.split(",")
		.map((v) => v.trim())
		.filter((v) => v && v !== "unset");
}

export function appleWebClient() {
	const clientId = process.env.AUTH_APPLE_CLIENT_ID?.trim();
	const teamId = process.env.AUTH_APPLE_TEAM_ID?.trim();
	const keyId = process.env.AUTH_APPLE_KEY_ID?.trim();
	const privateKey = process.env.AUTH_APPLE_PRIVATE_KEY?.trim();
	if (!clientId || !teamId || !keyId || !privateKey) {
		throw new ConvexError("Sign in with Apple isn't configured on this deployment");
	}
	return { clientId, teamId, keyId, privateKey };
}

export function randomToken(prefix = ""): string {
	const bytes = new Uint8Array(24);
	crypto.getRandomValues(bytes);
	let binary = "";
	for (const b of bytes) binary += String.fromCharCode(b);
	const b64 = btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
	return `${prefix}${b64}`;
}

export async function hashToken(value: string): Promise<string> {
	const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
	return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

export function providerOfMethod(method: string): OAuthProvider | null {
	if (method.startsWith("apple")) return "apple";
	if (method.startsWith("google")) return "google";
	return null;
}

export function normalizeEmail(email: string | undefined): string | undefined {
	const trimmed = email?.trim().toLowerCase();
	return trimmed ? trimmed : undefined;
}

/** Whether an email may join accounts: verified, and not an Apple relay address. */
export function joinableEmail(profile: OAuthProfile): string | undefined {
	const email = normalizeEmail(profile.email);
	if (!email || !profile.emailVerified || email.endsWith(RELAY_DOMAIN)) {
		return undefined;
	}
	return email;
}

export function providerComponent(provider: OAuthProvider) {
	return provider === "apple" ? components.authApple : components.authGoogle;
}

export async function userForNewAccount(
	ctx: QueryCtx,
	provider: OAuthProvider,
	profile: OAuthProfile,
): Promise<Id<"profile"> | null> {
	const link = await ctx.db
		.query("authLinks")
		.withIndex("by_redeeming", (q) => q.eq("redeeming", true).eq("provider", provider))
		.first();
	if (link !== null) return link.userId;

	const email = joinableEmail(profile);
	if (email === undefined) return null;

	// First match verified authIdentities, then fall back to existing profile rows
	// (covers Google accounts created before authIdentities existed and Better Auth profiles).
	const identities = await ctx.db
		.query("authIdentities")
		.withIndex("by_email", (q) => q.eq("email", email))
		.collect();
	const verifiedIdentity = identities.find((m) => m.emailVerified);
	if (verifiedIdentity !== undefined) {
		const existingProfile = await ctx.db.get(verifiedIdentity.userId);
		if (existingProfile !== null) return existingProfile._id;
	}

	const existingByEmail = await ctx.db
		.query("profile")
		.withIndex("by_email", (q) => q.eq("email", email))
		.first();
	if (existingByEmail && existingByEmail.emailVerified) {
		return existingByEmail._id;
	}
	return null;
}

export async function recordIdentity(
	ctx: MutationCtx,
	userId: Id<"profile">,
	provider: OAuthProvider,
	profile: OAuthProfile,
) {
	const existing = await ctx.db
		.query("authIdentities")
		.withIndex("by_account", (q) =>
			q.eq("provider", provider).eq("providerAccountId", profile.id),
		)
		.unique();
	const name = profile.name?.trim().slice(0, 64) || undefined;
	const fields = {
		userId,
		email: normalizeEmail(profile.email),
		emailVerified: profile.emailVerified,
		lastSignInAt: Date.now(),
	};
	if (existing === null) {
		await ctx.db.insert("authIdentities", {
			...fields,
			provider,
			providerAccountId: profile.id,
			name,
		});
	} else {
		await ctx.db.patch(existing._id, {
			...fields,
			name: existing.name ?? name,
		});
	}

	const user = await ctx.db.get(userId);
	if (user !== null) {
		const updates: { name?: string; image?: string; updatedAt: number } = {
			updatedAt: Date.now(),
		};
		let changed = false;
		if (!user.name && name) {
			updates.name = name;
			changed = true;
		}
		if (profile.picture && user.image !== profile.picture) {
			updates.image = profile.picture;
			changed = true;
		}
		if (changed) {
			await ctx.db.patch(userId, updates);
		}
	}
}

export async function sessionStartedAt(
	ctx: QueryCtx,
	userId: Id<"profile">,
): Promise<number | null> {
	const sessionId = (await ctx.auth.getUserIdentity())?.subject;
	if (!sessionId) return null;
	const sessions = await ctx.runQuery(components.auth.public.listSessions, {
		userId,
	});
	return sessions.find((s) => s.sessionId === sessionId)?.creationTime ?? null;
}

export async function requireRecentSignIn(ctx: QueryCtx, userId: Id<"profile">) {
	const startedAt = await sessionStartedAt(ctx, userId);
	if (startedAt === null || Date.now() - startedAt > RECENT_SIGN_IN_MS) {
		throw new ConvexError("SIGN_IN_AGAIN");
	}
}
