import { defineApp } from "convex/server";
import { v } from "convex/values";
import auth from "@convex-dev/auth/convex.config.js";
import apple from "@convex-dev/auth/components/apple/convex.config.js";
import google from "@convex-dev/auth/components/google/convex.config.js";

const app = defineApp({
	env: {
		AUTH_GOOGLE_CLIENT_ID: v.string(),
		AUTH_GOOGLE_CLIENT_SECRET: v.string(),
		AUTH_GOOGLE_CALLBACK_URL: v.optional(v.string()),
		AUTH_APPLE_CLIENT_ID: v.string(),
		AUTH_APPLE_TEAM_ID: v.string(),
		AUTH_APPLE_KEY_ID: v.string(),
		AUTH_APPLE_PRIVATE_KEY: v.string(),
		AUTH_APPLE_CALLBACK_URL: v.optional(v.string()),
	},
});

app.use(auth);

app.use(google, {
	httpPrefix: "/oauth/google",
	env: {
		CLIENT_ID: app.env.AUTH_GOOGLE_CLIENT_ID,
		CLIENT_SECRET: app.env.AUTH_GOOGLE_CLIENT_SECRET,
		CALLBACK_URL: app.env.AUTH_GOOGLE_CALLBACK_URL,
	},
});

app.use(apple, {
	httpPrefix: "/oauth/apple",
	env: {
		CLIENT_ID: app.env.AUTH_APPLE_CLIENT_ID,
		TEAM_ID: app.env.AUTH_APPLE_TEAM_ID,
		KEY_ID: app.env.AUTH_APPLE_KEY_ID,
		PRIVATE_KEY: app.env.AUTH_APPLE_PRIVATE_KEY,
		CALLBACK_URL: app.env.AUTH_APPLE_CALLBACK_URL,
	},
});

export default app;
