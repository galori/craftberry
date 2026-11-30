import { APPLE_APP_ATTESTATION_ROOT_CA_PEM } from "./appleRootCA";
import * as appattest from "./appattest";
import { AppleStoreVerifier } from "./appstore";
import type { StoreConfig } from "./appstore";
import { OpenAIIntentProvider } from "./openai";
import { handleRequest, PROFILE_ID } from "./service";
import type { ServiceConfig } from "./service";
import { DEFAULT_QUOTA, storeStub } from "./store";

export { GenerationStore } from "./store";

const STORE_NAME = "primary";

/**
 * Rate-limit key for a client address. Keyed with a Worker secret so the stored 8 bytes
 * cannot be reversed by enumerating an IPv4 space against a plain digest.
 */
export async function rateLimitClientKey(address: string, secret: string): Promise<string> {
	const key = await crypto.subtle.importKey(
		"raw",
		new TextEncoder().encode(secret),
		{ name: "HMAC", hash: "SHA-256" },
		false,
		["sign"],
	);
	const signature = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(address));
	return Array.from(new Uint8Array(signature).slice(0, 8), (b) =>
		b.toString(16).padStart(2, "0"),
	).join("");
}

function storeConfig(env: Env): StoreConfig | null {
	const bundleID = env.APP_STORE_BUNDLE_ID?.trim();
	const productID = env.APP_STORE_PRO_PRODUCT_ID?.trim();
	const rootCA = env.APP_STORE_ROOT_CA?.trim();
	const environment = env.APP_STORE_ENVIRONMENT;
	// Fail closed: an unsigned or unverifiable payload is never applied.
	if (
		!bundleID ||
		!productID ||
		!rootCA ||
		(environment !== "Sandbox" && environment !== "Production")
	) {
		return null;
	}
	return { bundleID, productID, environment, rootCA };
}

export function serviceConfig(env: Env): ServiceConfig | null {
	const appId = env.APP_ATTEST_APP_ID?.trim();
	const environment = env.APP_ATTEST_ENVIRONMENT;
	if (!appId || (environment !== "development" && environment !== "production")) return null;
	const versions = (env.APP_ATTEST_ALLOWED_BUNDLE_VERSIONS ?? "")
		.split(",")
		.map((value) => value.trim())
		.filter(Boolean);
	// Fail closed like the Swift server: an empty allowlist must never mean "accept any build".
	if (versions.length === 0) return null;
	return {
		appId,
		environment,
		allowedBundleVersions: versions,
		appleRootCA: APPLE_APP_ATTESTATION_ROOT_CA_PEM,
		profileID: PROFILE_ID,
		maxPromptCharacters: 600,
		maxRequestBytes: 65_536,
		challengeLifetimeMs: 300_000,
		quota: DEFAULT_QUOTA,
		store: storeConfig(env),
	};
}

export default {
	async fetch(request, env) {
		const config = serviceConfig(env);
		if (config === null) {
			return Response.json(
				{ error: "service_not_configured" },
				{ status: 503, headers: { "Cache-Control": "no-store" } },
			);
		}
		// The secret is set out of band; "UNSET" is an old placeholder value, still treated as missing.
		const rawKey = env.OPENAI_API_KEY?.trim();
		const apiKey = rawKey === "UNSET" ? "" : rawKey;
		// Fail closed: the rate-limit key must never fall back to a reversible digest.
		const rateLimitSecret = env.RATE_LIMIT_HMAC_KEY?.trim();
		if (!rateLimitSecret) {
			return Response.json(
				{ error: "rate_limit_not_configured" },
				{ status: 503, headers: { "Cache-Control": "no-store" } },
			);
		}
		const store = storeStub(env, STORE_NAME);
		// Only a keyed digest of the client address is stored, to rate-limit challenge requests.
		const address = request.headers.get("CF-Connecting-IP") ?? "unknown";
		const clientKey = await rateLimitClientKey(address, rateLimitSecret);
		return handleRequest(
			request,
			{
				store,
				verifier: appattest,
				provider: apiKey ? new OpenAIIntentProvider(apiKey) : null,
				config,
				storeVerifier: config.store === null ? null : new AppleStoreVerifier(config.store),
				now: () => Date.now(),
			},
			clientKey,
		);
	},
} satisfies ExportedHandler<Env>;
