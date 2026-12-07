import { getAuthUserId } from "@convex-dev/auth/server";
import { ConvexError, v } from "convex/values";
import { createLocalJWKSet, type JSONWebKeySet, type JWTVerifyGetKey } from "jose";
import { api, internal } from "./_generated/api";
import type { Id } from "./_generated/dataModel";
import { action, internalMutation, type ActionCtx } from "./_generated/server";
import {
	hashToken,
	nativeAudiences,
	randomToken,
	type OAuthProvider,
} from "./model/authHelpers";
import {
	createIdTokenTicket,
	JWKS_URLS,
	profileFromClaims,
	verifyIdToken,
	type IdTokenSignInResult,
} from "./model/idToken";

const vProvider = v.union(v.literal("apple"), v.literal("google"));

const idTokenArgs = {
	provider: vProvider,
	idToken: v.string(),
	nonce: v.string(),
	name: v.optional(v.string()),
};

const KEYS_TTL_MS = 10 * 60 * 1000;
const keySets = new Map<OAuthProvider, { keys: JWTVerifyGetKey; at: number }>();

async function providerKeys(provider: OAuthProvider): Promise<JWTVerifyGetKey> {
	const cached = keySets.get(provider);
	if (cached && Date.now() - cached.at < KEYS_TTL_MS) return cached.keys;
	const res = await fetch(JWKS_URLS[provider]);
	if (!res.ok) throw new Error(`Couldn't fetch ${provider}'s keys: ${res.status}`);
	const keys = createLocalJWKSet((await res.json()) as JSONWebKeySet);
	keySets.set(provider, { keys, at: Date.now() });
	return keys;
}

async function checkAndTicket(
	ctx: ActionCtx,
	args: { provider: OAuthProvider; idToken: string; nonce: string; name?: string },
	linkUserId?: Id<"profile">,
) {
	const claims = await verifyIdToken(args.idToken, {
		provider: args.provider,
		audiences: nativeAudiences(args.provider),
		nonce: args.nonce,
		keys: await providerKeys(args.provider),
	});
	const code = randomToken("sb_it_");
	await ctx.runMutation(internal.nativeSignIn.createTicket, {
		codeHash: await hashToken(code),
		nonceHash: await hashToken(args.nonce),
		provider: args.provider,
		profile: profileFromClaims(args.provider, claims, args.name),
		tokenExpiresAt: claims.exp * 1000,
		linkUserId,
	});
	return code;
}

const redemption = (provider: OAuthProvider) =>
	provider === "apple"
		? api.auth.completeSignInWithAppleIdToken
		: api.auth.completeSignInWithGoogleIdToken;

export const signInWithIdToken = action({
	args: idTokenArgs,
	handler: async (ctx, args): Promise<IdTokenSignInResult> => {
		const code = await checkAndTicket(ctx, args);
		return await ctx.runMutation(redemption(args.provider), { code });
	},
});

export const connectWithIdToken = action({
	args: idTokenArgs,
	handler: async (ctx, args): Promise<IdTokenSignInResult> => {
		const userId = await getAuthUserId<"profile">(ctx as never);
		if (userId === null) throw new ConvexError("Not signed in");
		const code = await checkAndTicket(ctx, args, userId);
		return await ctx.runMutation(redemption(args.provider), { code });
	},
});

export const createTicket = internalMutation({
	args: {
		codeHash: v.string(),
		nonceHash: v.string(),
		provider: vProvider,
		profile: v.any(),
		tokenExpiresAt: v.number(),
		linkUserId: v.optional(v.id("profile")),
	},
	handler: (ctx, args) => createIdTokenTicket(ctx, args),
});
