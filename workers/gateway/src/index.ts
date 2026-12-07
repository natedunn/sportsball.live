import { ROUTES, isAllowedTarget, verifyRouting } from "./routing.ts";

export interface Env {
	ROUTING_SECRET: string;
	ALLOWED_TARGETS: string;
	CALLBACK_LIMITER?: RateLimit;
}

const MAX_FORM_BYTES = 64 * 1024;

export default {
	async fetch(request: Request, env: Env): Promise<Response> {
		const url = new URL(request.url);
		const route = ROUTES[url.pathname as keyof typeof ROUTES];
		if (!route) {
			return url.pathname === "/" ? text(200, "Sportsball sign-in gateway.") : text(404, "Not found.");
		}
		const isPost = request.method === "POST";
		if (request.method !== "GET" && !(isPost && route.post)) {
			return text(405, "Method not allowed.");
		}

		const ip = request.headers.get("cf-connecting-ip") ?? "unknown";
		if (env.CALLBACK_LIMITER && !(await env.CALLBACK_LIMITER.limit({ key: ip })).success) {
			return text(429, "Too many sign-in attempts. Wait a minute and try again.");
		}

		let fields: [string, string][];
		if (isPost) {
			if (Number(request.headers.get("content-length") ?? 0) > MAX_FORM_BYTES) {
				return text(413, "Too large.");
			}
			const body = await request.text();
			if (body.length > MAX_FORM_BYTES) return text(413, "Too large.");
			fields = [...new URLSearchParams(body)];
		} else {
			fields = [...url.searchParams];
		}

		const state = fields.find(([key]) => key === "state")?.[1];
		const routing = state && (await verifyRouting(env.ROUTING_SECRET, route.route, state));
		if (!routing || !isAllowedTarget(routing.target, env.ALLOWED_TARGETS)) {
			console.warn("gateway: rejected callback", {
				route: route.route,
				hasState: !!state,
				routed: !!routing,
			});
			return text(400, "This sign-in link is invalid. Go back to Sportsball and try signing in again.");
		}

		const next = new URL(`${routing.target}${route.path}`);
		const forwarded = fields.map(([key, value]): [string, string] =>
			key === "state" ? [key, routing.state] : [key, value],
		);
		if (isPost) return postOn(next, forwarded);
		for (const [key, value] of forwarded) next.searchParams.append(key, value);
		return new Response(null, {
			status: 302,
			headers: {
				Location: next.toString(),
				"Cache-Control": "no-store",
				"Referrer-Policy": "no-referrer",
			},
		});
	},
} satisfies ExportedHandler<Env>;

function postOn(action: URL, fields: [string, string][]) {
	const nonce = crypto.randomUUID();
	const inputs = fields
		.map(([key, value]) => `<input type="hidden" name="${escape(key)}" value="${escape(value)}">`)
		.join("");
	const html = `<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Signing in…</title>
<form method="post" action="${escape(action.toString())}">${inputs}<noscript><button type="submit">Continue to Sportsball</button></noscript></form>
<script nonce="${nonce}">document.forms[0].submit()</script>`;
	return new Response(html, {
		status: 200,
		headers: {
			"Content-Type": "text/html; charset=utf-8",
			"Cache-Control": "no-store",
			"Referrer-Policy": "no-referrer",
			"Content-Security-Policy": `default-src 'none'; script-src 'nonce-${nonce}'; base-uri 'none'; frame-ancestors 'none'`,
		},
	});
}

function escape(value: string) {
	return value
		.replace(/&/g, "&amp;")
		.replace(/"/g, "&quot;")
		.replace(/</g, "&lt;")
		.replace(/>/g, "&gt;");
}

function text(status: number, body: string) {
	return new Response(body, {
		status,
		headers: {
			"Content-Type": "text/plain; charset=utf-8",
			"Cache-Control": "no-store",
		},
	});
}
