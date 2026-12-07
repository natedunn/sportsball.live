import { getAuthUserId, setupConvexAuth } from "@convex-dev/auth/server";
import { setupApple } from "@convex-dev/auth/methods/apple/server";
import { setupGoogle } from "@convex-dev/auth/methods/google/server";
import type { RegisteredMutation } from "convex/server";
import { ConvexError, v } from "convex/values";
import { components, internal } from "./_generated/api";
import { mutation, query, type QueryCtx } from "./_generated/server";
import { viaGateway } from "./authGateway";
import {
	allowedRedirectOrigins,
	providerEnabled,
	type OAuthProvider,
} from "./model/authHelpers";
import { redeemIdTokenTicket, type IdTokenSignInResult } from "./model/idToken";

const auth = setupConvexAuth({
	component: components.auth,
	usersTable: "profile",
});

export const { signOut, refreshSession, isAuthenticated } = auth;

const oauthCallbacks = {
	createUser: internal.users.createUser,
	onSignIn: internal.users.onSignIn,
};

const google = setupGoogle(auth, {
	component: components.authGoogle,
	allowedRedirectOrigins: allowedRedirectOrigins(),
}).attachUserCallbacks(oauthCallbacks);

export const startSignInWithGoogle = viaGateway("google", google.startSignInWithGoogle);
export const { completeSignInWithGoogle } = google;

const apple = setupApple(auth, {
	component: components.authApple,
	allowedRedirectOrigins: allowedRedirectOrigins(),
}).attachUserCallbacks(oauthCallbacks);

export const startSignInWithApple = viaGateway("apple", apple.startSignInWithApple);
export const { completeSignInWithApple } = apple;

// Native iOS ID-token redemption using the same Convex Auth session machinery
// and user callbacks as web sign-in (model/idToken.ts).
type BindMethod = (options: {
	name: string;
	createUser: typeof oauthCallbacks.createUser;
	onSignIn: typeof oauthCallbacks.onSignIn;
}) => { authMutation: (fn: unknown) => unknown };
const bindMethod = (auth as unknown as { bindMethod: BindMethod }).bindMethod;

const idTokenRedemption = (
	provider: OAuthProvider,
): RegisteredMutation<"public", { code: string }, Promise<IdTokenSignInResult>> =>
	bindMethod({
		name: `${provider}IdToken`,
		...oauthCallbacks,
	}).authMutation({
		args: { code: v.string() },
		handler: (ctx: never, { code }: { code: string }) =>
			redeemIdTokenTicket(ctx, provider, code),
	}) as RegisteredMutation<"public", { code: string }, Promise<IdTokenSignInResult>>;

export const completeSignInWithAppleIdToken: RegisteredMutation<
	"public",
	{ code: string },
	Promise<IdTokenSignInResult>
> = idTokenRedemption("apple");

export const completeSignInWithGoogleIdToken: RegisteredMutation<
	"public",
	{ code: string },
	Promise<IdTokenSignInResult>
> = idTokenRedemption("google");

/** Which OAuth providers are enabled on this deployment. */
export const availableProviders = query({
	args: {},
	handler: async () => ({
		apple: providerEnabled("apple"),
		google: providerEnabled("google"),
	}),
});

/** The signed-in user's profile row, or null when signed out. */
export async function getCurrentProfile(ctx: QueryCtx) {
	const userId = await getAuthUserId<"profile">(ctx);
	if (userId === null) return null;
	return await ctx.db.get(userId);
}

export const getCurrentUser = query({
	args: {},
	handler: async (ctx) => {
		const profile = await getCurrentProfile(ctx);
		if (!profile) return null;

		return {
			_id: profile._id,
			email: profile.email,
			name: profile.name,
			image: profile.image,
			username: profile.username,
			displayUsername: profile.displayUsername,
		};
	},
});

export const getUserByUsername = query({
	args: { username: v.string() },
	handler: async (ctx, args) => {
		const user = await ctx.db
			.query("profile")
			.withIndex("by_username", (q) => q.eq("username", args.username.toLowerCase()))
			.first();

		if (!user) return null;

		return {
			id: user._id,
			name: user.name,
			username: user.username,
			displayUsername: user.displayUsername,
			image: user.image,
			createdAt: user.createdAt,
		};
	},
});

const USERNAME_PATTERN = /^[a-z0-9_]{3,30}$/;

export const isUsernameAvailable = query({
	args: { username: v.string() },
	handler: async (ctx, args) => {
		const username = args.username.trim().toLowerCase();
		if (!USERNAME_PATTERN.test(username)) return false;

		const existing = await ctx.db
			.query("profile")
			.withIndex("by_username", (q) => q.eq("username", username))
			.first();
		if (!existing) return true;

		const current = await getCurrentProfile(ctx);
		return current !== null && existing._id === current._id;
	},
});

export const updateProfile = mutation({
	args: {
		name: v.optional(v.string()),
		username: v.optional(v.string()),
	},
	handler: async (ctx, args) => {
		const profile = await getCurrentProfile(ctx);
		if (!profile) throw new ConvexError("Not authenticated");

		const updates: {
			name?: string;
			username?: string;
			displayUsername?: string;
			updatedAt: number;
		} = { updatedAt: Date.now() };

		if (args.name !== undefined) {
			updates.name = args.name.trim() || undefined;
		}

		if (args.username !== undefined) {
			const username = args.username.trim().toLowerCase();
			if (!USERNAME_PATTERN.test(username)) {
				throw new ConvexError(
					"Username must be 3-30 characters: letters, numbers, and underscores",
				);
			}
			const existing = await ctx.db
				.query("profile")
				.withIndex("by_username", (q) => q.eq("username", username))
				.first();
			if (existing && existing._id !== profile._id) {
				throw new ConvexError("Username is already taken");
			}
			updates.username = username;
			updates.displayUsername = username;
		}

		await ctx.db.patch(profile._id, updates);
	},
});
