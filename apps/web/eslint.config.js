import js from "@eslint/js";
import pluginQuery from "@tanstack/eslint-plugin-query";
import pluginRouter from "@tanstack/eslint-plugin-router";
import reactHooks from "eslint-plugin-react-hooks";
import globals from "globals";
import tseslint from "typescript-eslint";

export default tseslint.config(
	{
		ignores: [
			"dist/",
			".output/",
			".tanstack/",
			".wrangler/",
			"public/",
			"src/routeTree.gen.ts",
		],
	},
	js.configs.recommended,
	tseslint.configs.recommended,
	pluginQuery.configs["flat/recommended"],
	pluginRouter.configs["flat/recommended"],
	{
		languageOptions: {
			globals: { ...globals.browser, ...globals.node },
		},
		plugins: { "react-hooks": reactHooks },
		rules: {
			// The classic hook rules. The plugin's recommended set adds React
			// Compiler rules, and this app doesn't use the compiler.
			"react-hooks/rules-of-hooks": "error",
			"react-hooks/exhaustive-deps": "warn",

			"@typescript-eslint/no-unused-vars": [
				"error",
				{
					argsIgnorePattern: "^_",
					varsIgnorePattern: "^_",
					caughtErrorsIgnorePattern: "^_",
					ignoreRestSiblings: true,
				},
			],
			// `interface Props extends Base {}` is the shadcn/ui component pattern
			"@typescript-eslint/no-empty-object-type": ["error", { allowInterfaces: "with-single-extends" }],
			"@typescript-eslint/no-explicit-any": "warn",
		},
	},
);
