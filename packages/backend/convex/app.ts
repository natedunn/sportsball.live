import { query } from "./_generated/server";
import { getCurrentProfile } from "./auth";

function parseCsvEnv(name: string): string[] {
	return (process.env[name] ?? "")
		.split(",")
		.map((item) => item.trim())
		.filter(Boolean);
}

/**
 * Deployment requirements checked by native apps before sign-in.
 *
 * `minimumSportsballIosBuild`: oldest iOS build still served by this deployment
 * (env `MINIMUM_SPORTSBALL_IOS_BUILD`). Null when unset. Fields are only ever
 * added here so older installed builds never break.
 */
export const requirements = query({
	args: {},
	handler: async () => {
		const raw = process.env.MINIMUM_SPORTSBALL_IOS_BUILD?.trim();
		return {
			minimumSportsballIosBuild: raw ? raw : null,
		};
	},
});

/**
 * Whether the signed-in user is listed in `DEVELOPER_USER_IDS` on this
 * deployment (Release builds show Settings -> Debug only to developers).
 */
export const developer = query({
	args: {},
	handler: async (ctx) => {
		const profile = await getCurrentProfile(ctx);
		if (!profile) return false;
		const allowed = parseCsvEnv("DEVELOPER_USER_IDS");
		return allowed.includes(String(profile._id));
	},
});
