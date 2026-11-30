// Not declared in cloudflare.config.ts, so a deploy never writes it; set with `cf workers secrets update`.
interface Env {
	OPENAI_API_KEY?: string;
	/** Keys the rate-limit digest of CF-Connecting-IP; absent answers 503 rate_limit_not_configured. */
	RATE_LIMIT_HMAC_KEY?: string;
	APP_STORE_BUNDLE_ID?: string;
	APP_STORE_PRO_PRODUCT_ID?: string;
	APP_STORE_ENVIRONMENT?: "Sandbox" | "Production";
	APP_STORE_ROOT_CA?: string;
}
