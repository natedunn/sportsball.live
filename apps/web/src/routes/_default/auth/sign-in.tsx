import { useEffect, useState } from "react";
import { useSignInWithApple } from "@convex-dev/auth/methods/apple/react";
import {
	useOauth,
	useSignInWithGoogle,
} from "@convex-dev/auth/methods/google/react";
import { convexQuery } from "@convex-dev/react-query";
import { useQuery } from "@tanstack/react-query";
import { createFileRoute, useNavigate } from "@tanstack/react-router";
import { useConvexAuth } from "convex/react";
import { ConvexError } from "convex/values";
import { api } from "~api";

import { Button } from "@/components/ui/button";

export const Route = createFileRoute("/_default/auth/sign-in")({
	component: SignInPage,
});

function SignInPage() {
	const { signIn: signInWithGoogle } = useSignInWithGoogle(api.auth);
	const { signIn: signInWithApple } = useSignInWithApple(api.auth);
	const { flowError } = useOauth();
	const { isLoading, isAuthenticated } = useConvexAuth();
	const { data: providers } = useQuery(convexQuery(api.auth.availableProviders, {}));
	const navigate = useNavigate();
	const [startError, setStartError] = useState<string | null>(null);

	useEffect(() => {
		if (isAuthenticated) navigate({ to: "/", replace: true });
	}, [isAuthenticated, navigate]);

	const handleAppleSignIn = async () => {
		setStartError(null);
		const result = await signInWithApple();
		if (result.status === "error") {
			console.error("Apple sign-in failed to start:", result.userError);
			setStartError("Couldn't start Apple sign-in. Please try again.");
		}
	};

	const handleGoogleSignIn = async () => {
		setStartError(null);
		const result = await signInWithGoogle();
		if (result.status === "error") {
			console.error("Google sign-in failed to start:", result.userError);
			setStartError("Couldn't start Google sign-in. Please try again.");
		}
	};

	const error = startError ?? (flowError ? flowErrorMessage(flowError) : null);
	const showApple = providers?.apple ?? true;
	const showGoogle = providers?.google ?? true;

	return (
		<div className="container py-8">
			<div className="mx-auto max-w-sm space-y-6">
				<div className="space-y-2 text-center">
					<h1 className="text-2xl font-bold">Sign In</h1>
					<p className="text-muted-foreground">
						Sign in to track favorites, custom lists, and settings
					</p>
				</div>
				{error && (
					<p role="alert" className="text-center text-sm text-destructive">
						{error}
					</p>
				)}
				<div className="space-y-3">
					{showApple && (
						<Button
							onClick={handleAppleSignIn}
							variant="outline"
							className="w-full"
							disabled={isLoading || isAuthenticated}
						>
							<svg className="mr-2 h-4 w-4" viewBox="0 0 24 24" aria-hidden="true">
								<path
									fill="currentColor"
									d="M17.05 20.28c-.98.95-2.05.8-3.08.35-1.09-.46-2.09-.48-3.24 0-1.44.62-2.2.44-3.06-.35C2.79 15.25 3.51 7.59 9.05 7.31c1.35.07 2.29.74 3.08.8 1.18-.24 2.31-.93 3.57-.84 1.51.12 2.65.72 3.4 1.8-3.12 1.87-2.38 5.98.48 7.13-.57 1.5-1.31 2.99-2.54 4.09zM12.03 7.25c-.15-2.23 1.66-4.07 3.74-4.25.29 2.58-2.34 4.5-3.74 4.25z"
								/>
							</svg>
							Continue with Apple
						</Button>
					)}
					{showGoogle && (
						<Button
							onClick={handleGoogleSignIn}
							variant="outline"
							className="w-full"
							disabled={isLoading || isAuthenticated}
						>
							<svg className="mr-2 h-4 w-4" viewBox="0 0 24 24" aria-hidden="true">
								<path
									fill="currentColor"
									d="M22.56 12.25c0-.78-.07-1.53-.2-2.25H12v4.26h5.92c-.26 1.37-1.04 2.53-2.21 3.31v2.77h3.57c2.08-1.92 3.28-4.74 3.28-8.09z"
								/>
								<path
									fill="currentColor"
									d="M12 23c2.97 0 5.46-.98 7.28-2.66l-3.57-2.77c-.98.66-2.23 1.06-3.71 1.06-2.86 0-5.29-1.93-6.16-4.53H2.18v2.84C3.99 20.53 7.7 23 12 23z"
								/>
								<path
									fill="currentColor"
									d="M5.84 14.09c-.22-.66-.35-1.36-.35-2.09s.13-1.43.35-2.09V7.07H2.18C1.43 8.55 1 10.22 1 12s.43 3.45 1.18 4.93l2.85-2.22.81-.62z"
								/>
								<path
									fill="currentColor"
									d="M12 5.38c1.62 0 3.06.56 4.21 1.64l3.15-3.15C17.45 2.09 14.97 1 12 1 7.7 1 3.99 3.47 2.18 7.07l3.66 2.84c.87-2.6 3.3-4.53 6.16-4.53z"
								/>
							</svg>
							Continue with Google
						</Button>
					)}
				</div>
			</div>
		</div>
	);
}

function flowErrorMessage(
	flowError: NonNullable<ReturnType<typeof useOauth>["flowError"]>,
): string {
	switch (flowError.error) {
		case "ACCESS_DENIED":
			return "Sign-in was cancelled.";
		case "EXPIRED":
			return "That sign-in took too long. Please try again.";
		case "INVALID_FLOW":
			return "This sign-in can't be completed here. Please try again.";
		case "OTHER_ERROR":
			if (flowError.cause instanceof ConvexError) {
				return typeof flowError.cause.data === "string"
					? flowError.cause.data
					: "Sign-in was declined.";
			}
			console.error("OAuth sign-in failed:", flowError.cause);
			return "Something went wrong during sign-in. Please try again.";
		default:
			flowError satisfies never;
			return "Something went wrong during sign-in. Please try again.";
	}
}
