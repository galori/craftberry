import { bindings, defineConfig, exports } from "cf/config";
import appAttestVersions from "../Config/app-attest-bundle-versions.json" with { type: "json" };
import * as entrypoint from "./src/index.ts" with { type: "cf-worker" };

// Two modes, each a separate Worker with its own Durable Object namespace, App Attest
// environment and secrets. `cf build --mode staging|production`; no mode means staging.
// OPENAI_API_KEY is deliberately not declared here: it is set once per Worker with
// `cf workers secrets update`, and deploys keep existing secrets (keepSecrets) without writing any.
const APP_ID = "N3G3T6D9G9.com.craftberry.app";

// The allowlist is shared with the Xcode release check (Config/app-attest-bundle-versions.json),
// so a bundle-version bump cannot diverge from the versions this Worker will attest.
const ALLOWED_BUNDLE_VERSIONS = appAttestVersions.allowedBundleVersions;
if (ALLOWED_BUNDLE_VERSIONS.length === 0) {
	throw new Error("Config/app-attest-bundle-versions.json must list at least one bundle version");
}

export default defineConfig(({ mode }) => {
	const production = mode === "production";
	const name = production ? "craftberry-generation-production" : "craftberry-generation-staging";
	return {
		worker: {
			name,
			compatibilityDate: "2026-11-23",
			entrypoint,
			exports: {
				GenerationStore: exports.durableObject({ storage: "sqlite" }),
			},
			env: {
				STORE: bindings.durableObject({ worker: name, exportName: "GenerationStore" }),
				APP_ATTEST_APP_ID: bindings.text(APP_ID),
				APP_ATTEST_ENVIRONMENT: bindings.text(production ? "production" : "development"),
				APP_ATTEST_ALLOWED_BUNDLE_VERSIONS: bindings.text(ALLOWED_BUNDLE_VERSIONS.join(",")),
			},
		},
	};
});
