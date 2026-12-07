import { SignJWT, decodeJwt, importPKCS8 } from "jose";
import { routingPrefix } from "../authGateway";
import { appleWebClient } from "./authHelpers";

export const APPLE_AUTHORIZE = "https://appleid.apple.com/auth/authorize";
const APPLE_TOKEN = "https://appleid.apple.com/auth/token";
const APPLE_REVOKE = "https://appleid.apple.com/auth/revoke";

export const REVOKE_CALLBACK_PATH = "/account/apple-revoke";
export const REVOCATION_TTL_MS = 15 * 60 * 1000;

export function revokeCallbackUrl(): string {
	const secret = process.env.AUTH_GATEWAY_SECRET;
	const gatewayCallback = process.env.AUTH_APPLE_CALLBACK_URL;
	if (secret && gatewayCallback) {
		return gatewayCallback.replace(/\/callback$/, "/revoke");
	}
	return `${process.env.CONVEX_SITE_URL}${REVOKE_CALLBACK_PATH}`;
}

export async function appleClientSecret(clientId: string): Promise<string> {
	const { teamId, keyId, privateKey } = appleWebClient();
	const pem = privateKey.trim().replace(/\\n/g, "\n");
	const key = await importPKCS8(
		pem.startsWith("-----BEGIN")
			? pem
			: `-----BEGIN PRIVATE KEY-----\n${pem.replace(/\s+/g, "")}\n-----END PRIVATE KEY-----`,
		"ES256",
	);
	const now = Math.floor(Date.now() / 1000);
	return await new SignJWT({})
		.setProtectedHeader({ alg: "ES256", kid: keyId })
		.setIssuer(teamId)
		.setSubject(clientId)
		.setAudience("https://appleid.apple.com")
		.setIssuedAt(now)
		.setExpirationTime(now + 300)
		.sign(key);
}

export async function revokeAuthorizeUrl(state: string): Promise<string> {
	const url = new URL(APPLE_AUTHORIZE);
	url.searchParams.set("client_id", appleWebClient().clientId);
	url.searchParams.set("redirect_uri", revokeCallbackUrl());
	url.searchParams.set("response_type", "code");
	url.searchParams.set("response_mode", "query");
	const secret = process.env.AUTH_GATEWAY_SECRET;
	const target = process.env.CONVEX_SITE_URL;
	const prefixedState =
		secret && target ? `${await routingPrefix(secret, "apple-revoke", target)}${state}` : state;
	url.searchParams.set("state", prefixedState);
	return url.toString();
}

export async function exchangeAndRevoke(args: {
	code: string;
	clientId: string;
	redirectUri?: string;
}): Promise<string> {
	const clientSecret = await appleClientSecret(args.clientId);
	const body = new URLSearchParams({
		grant_type: "authorization_code",
		code: args.code,
		client_id: args.clientId,
		client_secret: clientSecret,
	});
	if (args.redirectUri) body.set("redirect_uri", args.redirectUri);

	const res = await fetch(APPLE_TOKEN, {
		method: "POST",
		headers: { "Content-Type": "application/x-www-form-urlencoded" },
		body,
	});
	if (!res.ok) {
		throw new Error(`Apple token exchange failed: ${res.status} ${await res.text()}`);
	}
	const tokens = (await res.json()) as {
		id_token?: string;
		refresh_token?: string;
		access_token?: string;
	};
	const sub = tokens.id_token ? decodeJwt(tokens.id_token).sub : undefined;
	if (!sub) throw new Error("Apple returned no id_token");
	const token = tokens.refresh_token ?? tokens.access_token;
	if (!token) throw new Error("Apple returned no token to revoke");

	const revoke = await fetch(APPLE_REVOKE, {
		method: "POST",
		headers: { "Content-Type": "application/x-www-form-urlencoded" },
		body: new URLSearchParams({
			client_id: args.clientId,
			client_secret: clientSecret,
			token,
			token_type_hint: tokens.refresh_token ? "refresh_token" : "access_token",
		}),
	});
	if (!revoke.ok) {
		throw new Error(`Apple revoke failed: ${revoke.status} ${await revoke.text()}`);
	}
	return sub;
}
