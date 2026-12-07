import { v } from "convex/values";
import { internalMutation } from "./_generated/server";
import {
	normalizeEmail,
	providerOfMethod,
	recordIdentity,
	userForNewAccount,
	type OAuthProfile,
} from "./model/authHelpers";
import { generateRandomUsername } from "./randomUsername";

const vOAuthMethod = v.object({
	name: v.string(),
	profile: v.any(),
});

/**
 * Called by Convex Auth the first time it sees an Apple or Google account
 * (web redirect or native iOS ID token). Links to an existing profile via
 * active connect token (`authLinks`) or matching verified email (excluding
 * Apple Private Relay), and migrates legacy Better Auth favorites if needed.
 */
export const createUser = internalMutation({
	args: { method: vOAuthMethod },
	returns: v.id("profile"),
	handler: async (ctx, args) => {
		const provider = providerOfMethod(args.method.name);
		const raw = args.method.profile as OAuthProfile;
		const now = Date.now();

		if (provider !== null) {
			const existingId = await userForNewAccount(ctx, provider, raw);
			if (existingId !== null) {
				const existing = await ctx.db.get(existingId);
				if (existing) {
					if (existing.authUserId) {
						const favorites = await ctx.db
							.query("favoriteTeams")
							.withIndex("by_user", (q) => q.eq("userId", existing.authUserId!))
							.collect();
						for (const favorite of favorites) {
							await ctx.db.patch(favorite._id, { userId: String(existing._id) });
						}
					}
					await ctx.db.patch(existing._id, {
						authUserId: undefined,
						emailVerified: existing.emailVerified || Boolean(raw.emailVerified),
						image: existing.image ?? raw.picture,
						updatedAt: now,
					});
					await recordIdentity(ctx, existing._id, provider, raw);
					return existing._id;
				}
			}
		}

		const username = generateRandomUsername().toLowerCase();
		const email = normalizeEmail(raw.email) ?? `${provider ?? "user"}-${raw.id}@users.sportsball.live`;
		const userId = await ctx.db.insert("profile", {
			email,
			name: raw.name?.trim() || undefined,
			image: raw.picture,
			emailVerified: Boolean(raw.emailVerified),
			username,
			displayUsername: username,
			createdAt: now,
			updatedAt: now,
		});
		if (provider !== null) {
			await recordIdentity(ctx, userId, provider, raw);
		}
		return userId;
	},
});

/** Runs on every Apple or Google sign-in (web or iOS). */
export const onSignIn = internalMutation({
	args: { method: vOAuthMethod, userId: v.id("profile") },
	returns: v.null(),
	handler: async (ctx, args) => {
		const provider = providerOfMethod(args.method.name);
		const raw = args.method.profile as OAuthProfile;
		if (provider !== null) {
			await recordIdentity(ctx, args.userId, provider, raw);
		}
		return null;
	},
});
