import js from "@eslint/js";
import convexPlugin from "@convex-dev/eslint-plugin";
import globals from "globals";
import tseslint from "typescript-eslint";

export default tseslint.config(
	{
		ignores: ["convex/_generated/", ".convex/"],
	},
	js.configs.recommended,
	tseslint.configs.recommended,
	convexPlugin.configs.recommended,
	{
		languageOptions: {
			globals: { ...globals.node },
		},
		rules: {
			"@typescript-eslint/no-unused-vars": [
				"error",
				{
					argsIgnorePattern: "^_",
					varsIgnorePattern: "^_",
					caughtErrorsIgnorePattern: "^_",
					ignoreRestSiblings: true,
				},
			],
			"@typescript-eslint/no-explicit-any": "warn",
		},
	},
	{
		files: ["convex/**/*.ts"],
		plugins: { "@convex-dev": convexPlugin },
		rules: {
			// ctx.db.get("table", id) style; the codebase uses ctx.db.get(id)
			"@convex-dev/explicit-table-ids": "off",
			// The codebase reads process.env directly rather than declared convex.config env
			"@convex-dev/no-process-env": "off",
			// Prefix indexes cost storage but dropping them is a schema change
			"@convex-dev/no-duplicate-indexes": "warn",
		},
	},
);
