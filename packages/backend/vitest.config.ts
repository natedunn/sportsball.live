import { defineConfig } from "vitest/config";
import { resolve } from "path";

export default defineConfig({
	test: {
		environment: "node",
		globals: true,
	},
	resolve: {
		alias: {
			"@convex": resolve(__dirname, "./convex"),
		},
	},
});
