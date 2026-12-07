import { getAuthUserId } from "@convex-dev/auth/server";
import { ConvexError, v } from "convex/values";
import { components, internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import {
	action,
	internalMutation,
	mutation,
	query,
	type QueryCtx,
} from "./_generated/server";
import {
	allowedRedirectOrigins,
	hashToken,
	nativeAudiences,
	providerEnabled,
	randomToken,
	requireRecentSignIn,
} from "./model/authHelpers";
import {
	exchangeAndRevoke,
	REVOCATION_TTL_MS,
	revokeAuthorizeUrl,
} from "./model/appleRevoke";

export const DELETE_CONFIRMATION = "delete my account";

async function appleConnected(ctx: QueryCtx, userId: Id<"profile">): Promise<boolean> {
	const identities = await ctx.db
		.query("authIdentities")
		.withIndex("by_user", (q) => q.eq("userId", userId))
		.collect();
	return identities.some((i) => i.provider === "apple");
}

async function appleRevokedRecently(ctx: QueryCtx, userId: Id<"profile">): Promise<boolean> {
	const rows = await ctx.db
		.query("appleRevocations")
		.withIndex("by_user", (q) => q.eq("userId", userId))
		.collect();
	return rows.some(
		(r) => r.revokedAt !== undefined && Date.now() - r.revokedAt < REVOCATION_TTL_MS,
	);
}

export const deletionStatus = query({
	args: {},
	handler: async (ctx) => {
		const userId = await getAuthUserId<"profile">(ctx);
		if (userId === null) return null;
		const apple = await appleConnected(ctx, userId);
		return {
			confirmation: DELETE_CONFIRMATION,
			needsApple: apple && !(await appleRevokedRecently(ctx, userId)),
		};
	},
});

export const deleteAccount = mutation({
	args: { confirmation: v.string() },
	handler: async (ctx, { confirmation }) => {
		const userId = await getAuthUserId<"profile">(ctx);
		if (userId === null) throw new ConvexError("Not authenticated");
		if (confirmation.trim().toLowerCase() !== DELETE_CONFIRMATION) {
			throw new ConvexError(`Type "${DELETE_CONFIRMATION}" to confirm`);
		}
		if (await appleConnected(ctx, userId)) {
			if (!(await appleRevokedRecently(ctx, userId))) {
				throw new ConvexError("CONFIRM_WITH_APPLE");
			}
		} else {
			await requireRecentSignIn(ctx, userId);
		}

		// Revoke all sessions and unlink component accounts immediately.
		const sessions = await ctx.runQuery(components.auth.public.listSessions, {
			userId,
		});
		if (sessions.length > 0) {
			await ctx.runMutation(components.auth.public.revokeSessions, {
				sessionIds: sessions.map((s) => s.sessionId),
			});
		}
		await ctx.runMutation(components.authApple.provider.deleteUser, { userId });
		await ctx.runMutation(components.authGoogle.provider.deleteUser, { userId });

		// Delete user-owned rows across all Sportsball tables.
		const favorites = await ctx.db
			.query("favoriteTeams")
			.withIndex("by_user", (q) => q.eq("userId", String(userId)))
			.collect();
		for (const row of favorites) await ctx.db.delete(row._id);

		const identities = await ctx.db
			.query("authIdentities")
			.withIndex("by_user", (q) => q.eq("userId", userId))
			.collect();
		for (const row of identities) await ctx.db.delete(row._id);

		const links = await ctx.db
			.query("authLinks")
			.withIndex("by_user", (q) => q.eq("userId", userId))
			.collect();
		for (const row of links) await ctx.db.delete(row._id);

		const revocations = await ctx.db
			.query("appleRevocations")
			.withIndex("by_user", (q) => q.eq("userId", userId))
			.collect();
		for (const row of revocations) await ctx.db.delete(row._id);

		const tickets = await ctx.db
			.query("idTokenTickets")
			.withIndex("by_link", (q) => q.eq("linkUserId", userId))
			.collect();
		for (const row of tickets) await ctx.db.delete(row._id);

		const legacySessions = await ctx.db
			.query("sessions")
			.withIndex("by_userId", (q) => q.eq("userId", userId))
			.collect();
		for (const row of legacySessions) await ctx.db.delete(row._id);

		const legacyAccounts = await ctx.db
			.query("accounts")
			.withIndex("by_userId", (q) => q.eq("userId", userId))
			.collect();
		for (const row of legacyAccounts) await ctx.db.delete(row._id);

		await ctx.db.delete(userId);
	},
});

export const startAppleRevoke = mutation({
	args: { redirectTo: v.string(), confirmation: v.string() },
	handler: async (ctx, { redirectTo, confirmation }): Promise<string> => {
		const userId = await getAuthUserId<"profile">(ctx);
		if (userId === null) throw new ConvexError("Not authenticated");
		if (confirmation.trim().toLowerCase() !== DELETE_CONFIRMATION) {
			throw new ConvexError(`Type "${DELETE_CONFIRMATION}" to confirm`);
		}
		if (!providerEnabled("apple")) {
			throw new ConvexError("Apple isn't set up here");
		}
		const origin = URL.canParse(redirectTo) ? new URL(redirectTo).origin : "";
		if (!allowedRedirectOrigins().includes(origin)) {
			throw new ConvexError("That page can't confirm with Apple");
		}
		const state = randomToken();
		await ctx.db.insert("appleRevocations", {
			userId,
			stateHash: await hashToken(state),
			redirectTo,
			expiresAt: Date.now() + REVOCATION_TTL_MS,
		});
		return await revokeAuthorizeUrl(state);
	},
});

export const claimAppleRevoke = internalMutation({
	args: { stateHash: v.string() },
	handler: async (ctx, { stateHash }) => {
		const row = await ctx.db
			.query("appleRevocations")
			.withIndex("by_state", (q) => q.eq("stateHash", stateHash))
			.unique();
		if (row === null || row.revokedAt !== undefined) return null;
		await ctx.db.patch(row._id, { stateHash: `used:${row._id}` });
		if (row.expiresAt < Date.now()) {
			return { redirectTo: row.redirectTo, userId: null };
		}
		return { redirectTo: row.redirectTo, userId: row.userId };
	},
});

export const markAppleRevoked = internalMutation({
	args: { userId: v.id("profile"), sub: v.string() },
	handler: async (ctx, { userId, sub }): Promise<boolean> => {
		const identity = await ctx.db
			.query("authIdentities")
			.withIndex("by_account", (q) =>
				q.eq("provider", "apple").eq("providerAccountId", sub),
			)
			.unique();
		if (identity === null || identity.userId !== userId) return false;
		await ctx.db.insert("appleRevocations", {
			userId,
			stateHash: `revoked:${sub}:${Date.now()}`,
			redirectTo: "",
			expiresAt: Date.now() + REVOCATION_TTL_MS,
			revokedAt: Date.now(),
		});
		return true;
	},
});

export const revokeAppleWithCode = action({
	args: { code: v.string(), bundleId: v.string() },
	handler: async (ctx, { code, bundleId }) => {
		const userId = await getAuthUserId<"profile">(ctx as never);
		if (userId === null) throw new ConvexError("Not signed in");
		if (!nativeAudiences("apple").includes(bundleId)) {
			throw new ConvexError("Unknown app");
		}
		const sub = await exchangeAndRevoke({ code, clientId: bundleId });
		const ok = await ctx.runMutation(internal.account.markAppleRevoked, {
			userId,
			sub,
		});
		if (!ok) {
			throw new ConvexError(
				"That Apple account isn't the one connected to this Sportsball account",
			);
		}
	},
});
