import { getAuthUserId } from "@convex-dev/auth/server";
import { ConvexError, v } from "convex/values";
import { api } from "./_generated/api";
import { mutation, query, type MutationCtx } from "./_generated/server";
import {
	hashToken,
	LINK_TTL_MS,
	PROVIDER_LABELS,
	providerComponent,
	providerEnabled,
	RECENT_SIGN_IN_MS,
	sessionStartedAt,
	type OAuthProvider,
} from "./model/authHelpers";
import { takenMessage } from "./model/idToken";

const vProvider = v.union(v.literal("apple"), v.literal("google"));

export const LAST_WAY_IN =
	"That's your last way to sign in. Connect another provider first.";

export const mine = query({
	args: {},
	handler: async (ctx) => {
		const userId = await getAuthUserId<"profile">(ctx);
		if (userId === null) return null;

		const identities = await ctx.db
			.query("authIdentities")
			.withIndex("by_user", (q) => q.eq("userId", userId))
			.collect();

		const provider = (p: OAuthProvider) => {
			const ids = identities.filter((i) => i.provider === p);
			return {
				enabled: providerEnabled(p),
				accounts: ids.map((i) => ({
					email: i.email ?? null,
					emailVerified: i.emailVerified,
					lastSignInAt: i.lastSignInAt,
				})),
			};
		};

		const distinctProviders = new Set(identities.map((i) => i.provider));
		const startedAt = await sessionStartedAt(ctx, userId);

		return {
			apple: provider("apple"),
			google: provider("google"),
			total: distinctProviders.size,
			recentUntil: startedAt === null ? null : startedAt + RECENT_SIGN_IN_MS,
		};
	},
});

const startRefs = {
	apple: api.auth.startSignInWithApple,
	google: api.auth.startSignInWithGoogle,
};

const completeRefs = {
	apple: api.auth.completeSignInWithApple,
	google: api.auth.completeSignInWithGoogle,
};

type StartResult = { redirect: string; state: string };
type CompleteResult = {
	status: "complete";
	tokens: {
		accessToken: string;
		refreshToken: string;
		refreshTokenExpiresAt: number;
		userId: string;
	};
};

async function startConnect(
	ctx: MutationCtx,
	provider: OAuthProvider,
	redirectTo: string,
): Promise<StartResult> {
	const userId = await getAuthUserId<"profile">(ctx);
	if (userId === null) throw new ConvexError("Not authenticated");
	if (!providerEnabled(provider)) {
		throw new ConvexError(`${PROVIDER_LABELS[provider]} isn't set up here`);
	}
	const start: StartResult = await ctx.runMutation(startRefs[provider], {
		redirectTo,
	});
	await ctx.db.insert("authLinks", {
		userId,
		provider,
		stateHash: await hashToken(start.state),
		expiresAt: Date.now() + LINK_TTL_MS,
		redeeming: false,
	});
	return start;
}

async function completeConnect(
	ctx: MutationCtx,
	provider: OAuthProvider,
	args: { code: string; state: string },
): Promise<CompleteResult> {
	const label = PROVIDER_LABELS[provider];
	const stateHash = await hashToken(args.state);
	const link = await ctx.db
		.query("authLinks")
		.withIndex("by_state", (q) => q.eq("stateHash", stateHash))
		.unique();
	if (link === null || link.provider !== provider || link.expiresAt < Date.now()) {
		throw new ConvexError(`That took too long. Connect ${label} again.`);
	}
	const caller = await getAuthUserId<"profile">(ctx);
	if (caller !== null && caller !== link.userId) {
		throw new ConvexError(
			`You're signed in to a different account now. Connect ${label} again.`,
		);
	}

	await ctx.db.patch(link._id, { redeeming: true });
	const result = await ctx.runMutation(completeRefs[provider], args);
	if (result.status !== "complete") {
		throw new ConvexError(`That took too long. Connect ${label} again.`);
	}
	if (result.tokens.userId !== link.userId) {
		throw new ConvexError(takenMessage(provider));
	}
	await ctx.db.delete(link._id);
	return result as CompleteResult;
}

export const startConnectWithApple = mutation({
	args: { redirectTo: v.string() },
	handler: (ctx, { redirectTo }) => startConnect(ctx, "apple", redirectTo),
});

export const completeConnectWithApple = mutation({
	args: { code: v.string(), state: v.string() },
	handler: (ctx, args) => completeConnect(ctx, "apple", args),
});

export const startConnectWithGoogle = mutation({
	args: { redirectTo: v.string() },
	handler: (ctx, { redirectTo }) => startConnect(ctx, "google", redirectTo),
});

export const completeConnectWithGoogle = mutation({
	args: { code: v.string(), state: v.string() },
	handler: (ctx, args) => completeConnect(ctx, "google", args),
});

export const disconnect = mutation({
	args: { provider: vProvider },
	handler: async (ctx, { provider }) => {
		const userId = await getAuthUserId<"profile">(ctx);
		if (userId === null) throw new ConvexError("Not authenticated");

		const identities = await ctx.db
			.query("authIdentities")
			.withIndex("by_user", (q) => q.eq("userId", userId))
			.collect();
		const targetIds = identities.filter((i) => i.provider === provider);
		if (targetIds.length === 0) return;

		const distinctProviders = new Set(identities.map((i) => i.provider));
		if (distinctProviders.size <= 1) {
			throw new ConvexError(LAST_WAY_IN);
		}

		for (const row of targetIds) {
			await ctx.db.delete(row._id);
		}
		await ctx.runMutation(providerComponent(provider).provider.deleteUser, {
			userId,
		});
	},
});
