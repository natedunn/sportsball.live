import { ConvexError } from "convex/values";
import { errors, jwtVerify, type JWTPayload, type JWTVerifyGetKey } from "jose";
import type { Id } from "../_generated/dataModel";
import type { MutationCtx } from "../_generated/server";
import {
	hashToken,
	PROVIDER_LABELS,
	providerComponent,
	recordIdentity,
	type OAuthProfile,
	type OAuthProvider,
} from "./authHelpers";

export const ISSUERS: Record<OAuthProvider, string[]> = {
	apple: ["https://appleid.apple.com"],
	google: ["https://accounts.google.com", "accounts.google.com"],
};

export const JWKS_URLS: Record<OAuthProvider, string> = {
	apple: "https://appleid.apple.com/auth/keys",
	google: "https://www.googleapis.com/oauth2/v3/certs",
};

export const TICKET_TTL_MS = 2 * 60 * 1000;

export type IdTokenError =
	| "INVALID_TOKEN"
	| "WRONG_AUDIENCE"
	| "WRONG_NONCE"
	| "EXPIRED"
	| "NOT_CONFIGURED"
	| "NONCE_USED";

export type VerifiedIdToken = JWTPayload & {
	sub: string;
	email?: string;
	email_verified?: boolean | string;
	name?: string;
	nonce?: string;
	hd?: string;
	picture?: string;
	exp: number;
};

export async function verifyIdToken(
	token: string,
	options: {
		provider: OAuthProvider;
		audiences: string[];
		nonce: string;
		keys: JWTVerifyGetKey;
	},
): Promise<VerifiedIdToken> {
	if (options.audiences.length === 0) {
		throw new ConvexError<IdTokenError>("NOT_CONFIGURED");
	}
	let payload: JWTPayload;
	try {
		({ payload } = await jwtVerify(token, options.keys, {
			issuer: ISSUERS[options.provider],
			audience: options.audiences,
			algorithms: ["RS256", "ES256"],
			requiredClaims: ["sub", "exp", "iat"],
		}));
	} catch (e) {
		if (e instanceof errors.JWTExpired) {
			throw new ConvexError<IdTokenError>("EXPIRED");
		}
		if (e instanceof errors.JWTClaimValidationFailed && e.claim === "aud") {
			throw new ConvexError<IdTokenError>("WRONG_AUDIENCE");
		}
		throw new ConvexError<IdTokenError>("INVALID_TOKEN");
	}
	if (typeof payload.sub !== "string" || payload.sub === "") {
		throw new ConvexError<IdTokenError>("INVALID_TOKEN");
	}
	if (payload.nonce !== (await hashToken(options.nonce))) {
		throw new ConvexError<IdTokenError>("WRONG_NONCE");
	}
	return payload as VerifiedIdToken;
}

export function profileFromClaims(
	provider: OAuthProvider,
	claims: VerifiedIdToken,
	name?: string,
): OAuthProfile & Record<string, unknown> {
	const verified = claims.email_verified === true || claims.email_verified === "true";
	if (provider === "apple") {
		const trimmed = name?.trim();
		return {
			id: claims.sub,
			email: claims.email,
			emailVerified: verified,
			name: trimmed && trimmed.length <= 256 ? trimmed : undefined,
		};
	}
	return {
		id: claims.sub,
		email: claims.email,
		emailVerified: claims.email_verified === true,
		hostedDomain: typeof claims.hd === "string" ? claims.hd : undefined,
		name: claims.name,
		picture: typeof claims.picture === "string" ? claims.picture : undefined,
	};
}

export async function createIdTokenTicket(
	ctx: MutationCtx,
	args: {
		codeHash: string;
		nonceHash: string;
		provider: OAuthProvider;
		profile: OAuthProfile;
		tokenExpiresAt: number;
		linkUserId?: Id<"profile">;
	},
) {
	const used = await ctx.db
		.query("idTokenTickets")
		.withIndex("by_nonce", (q) => q.eq("nonceHash", args.nonceHash))
		.first();
	if (used !== null) throw new ConvexError<IdTokenError>("NONCE_USED");

	await ctx.db.insert("idTokenTickets", {
		codeHash: args.codeHash,
		nonceHash: args.nonceHash,
		provider: args.provider,
		profile: args.profile,
		linkUserId: args.linkUserId,
		expiresAt: Math.max(args.tokenExpiresAt, Date.now() + TICKET_TTL_MS),
		redeemed: false,
	});
}

export type IdTokenSignInResult =
	| {
			status: "complete";
			tokens: {
				accessToken: string;
				refreshToken: string;
				refreshTokenExpiresAt: number;
				userId: string;
			};
	  }
	| { status: "connected" }
	| { status: "error"; userError: { error: "INVALID_CODE" } };

export const takenMessage = (provider: OAuthProvider) =>
	`That ${PROVIDER_LABELS[provider]} account is already connected to another Sportsball account.`;

type AuthHelpers = {
	completeSignIn(args: {
		userId: string;
		profile: OAuthProfile;
		authenticatedBy: object;
	}): Promise<Extract<IdTokenSignInResult, { status: "complete" }>["tokens"]>;
	completeSignUp(args: {
		profile: OAuthProfile;
		authenticatedBy: object;
	}): Promise<Extract<IdTokenSignInResult, { status: "complete" }>["tokens"]>;
};

export async function redeemIdTokenTicket(
	ctx: MutationCtx & { convexAuth: AuthHelpers },
	provider: OAuthProvider,
	code: string,
): Promise<IdTokenSignInResult> {
	const codeHash = await hashToken(code);
	const ticket = await ctx.db
		.query("idTokenTickets")
		.withIndex("by_code", (q) => q.eq("codeHash", codeHash))
		.unique();
	if (
		ticket === null ||
		ticket.redeemed ||
		ticket.provider !== provider ||
		Date.now() - ticket._creationTime > TICKET_TTL_MS
	) {
		return { status: "error", userError: { error: "INVALID_CODE" } };
	}
	await ctx.db.patch(ticket._id, { redeemed: true });

	const profile = ticket.profile as OAuthProfile;
	const component = providerComponent(provider);
	const existing = (await ctx.runQuery(component.provider.getUserIdByAccount, {
		providerAccountId: profile.id,
	})) as Id<"profile"> | null;

	if (ticket.linkUserId !== undefined) {
		if (existing !== null && existing !== ticket.linkUserId) {
			throw new ConvexError(takenMessage(provider));
		}
		if (existing === null) {
			await ctx.runMutation(component.provider._internal_dangerous_createAccount, {
				providerAccountId: profile.id,
				userId: ticket.linkUserId,
			});
		}
		await recordIdentity(ctx, ticket.linkUserId, provider, profile);
		return { status: "connected" };
	}

	if (existing !== null) {
		const tokens = await ctx.convexAuth.completeSignIn({
			userId: existing,
			profile,
			authenticatedBy: component,
		});
		return { status: "complete", tokens };
	}

	const tokens = await ctx.convexAuth.completeSignUp({
		profile,
		authenticatedBy: component,
	});
	await ctx.runMutation(component.provider._internal_dangerous_createAccount, {
		providerAccountId: profile.id,
		userId: tokens.userId,
	});
	return { status: "complete", tokens };
}
