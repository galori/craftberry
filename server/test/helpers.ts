import { env } from "cloudflare:test";
import { AppAttestError } from "../src/appattest";
import type { StoreVerifier, VerifiedNotification, VerifiedTransaction } from "../src/appstore";
import { base64Encode, base64URL, sha256 } from "../src/encoding";
import type { IntentProvider } from "../src/openai";
import { canonicalClientData, handleRequest, PROFILE_ID } from "../src/service";
import type { ServiceConfig, ServiceDeps, Verifier } from "../src/service";
import { DEFAULT_QUOTA, storeStub } from "../src/store";

export const PRO_BUNDLE_ID = "com.craftberry.app";
export const PRO_PRODUCT_ID = "com.craftberry.app.pro.monthly";

let counter = 0;
export function freshStore() {
	return storeStub(env, `test-${crypto.randomUUID()}-${counter++}`);
}

export const READY_INTENT = JSON.stringify({
	schemaVersion: 1,
	outcome: "ready",
	message: "Ready",
	shortDescription: "A sword pack.",
	sword: { displayName: "Harbor" },
	materialSwordSet: null,
});

export function baseConfig(): ServiceConfig {
	return {
		appId: "TEAM.com.craftberry.app",
		environment: "development",
		allowedBundleVersions: ["1"],
		appleRootCA: "pem",
		profileID: PROFILE_ID,
		maxPromptCharacters: 600,
		maxRequestBytes: 65_536,
		challengeLifetimeMs: 300_000,
		quota: DEFAULT_QUOTA,
		store: {
			bundleID: PRO_BUNDLE_ID,
			productID: PRO_PRODUCT_ID,
			environment: "Sandbox",
			rootCA: "pem",
		},
	};
}

/** Accepts any attestation/assertion unless told otherwise; assertion counter = previous + 1. */
export class FakeVerifier implements Verifier {
	attestationError: AppAttestError | null = null;
	assertionError: AppAttestError | null = null;
	assertionCounterOverride: number | null = null;
	async verifyAttestation() {
		if (this.attestationError) throw this.attestationError;
		return { publicKeyDer: new Uint8Array([1, 2, 3]), receipt: new Uint8Array([4, 5]), counter: 0 };
	}
	async verifyAssertion(input: { previousCounter: number }) {
		if (this.assertionError) throw this.assertionError;
		return { counter: this.assertionCounterOverride ?? input.previousCounter + 1 };
	}
}

export class FakeProvider implements IntentProvider {
	calls = 0;
	failNext = false;
	async generateIntent(_prompt?: string): Promise<string> {
		this.calls++;
		if (this.failNext) {
			this.failNext = false;
			throw new Error("provider down");
		}
		return READY_INTENT;
	}
}

/** Issues signed-looking StoreKit payloads; the real verifier is tested separately. */
export class FakeStoreVerifier implements StoreVerifier {
	transactionError: Error | null = null;
	notificationError: Error | null = null;
	expiresInMs: number | null = 30 * 86_400_000;
	revoked = false;
	productID = PRO_PRODUCT_ID;
	notificationType = "SUBSCRIBED";
	subtype: string | null = null;
	gracePeriodEndsAt: number | null = null;

	constructor(private readonly clock: { now: number }) {}

	transaction(): VerifiedTransaction {
		return {
			transactionID: "transaction-1",
			originalTransactionID: "original-1",
			bundleID: PRO_BUNDLE_ID,
			productID: this.productID,
			environment: "Sandbox",
			expiresAt: this.expiresInMs === null ? null : this.clock.now + this.expiresInMs,
			revoked: this.revoked,
			expirationReason: null,
		};
	}

	async verifyTransaction(): Promise<VerifiedTransaction> {
		if (this.transactionError) throw this.transactionError;
		return this.transaction();
	}

	async verifyNotification(): Promise<VerifiedNotification> {
		if (this.notificationError) throw this.notificationError;
		return {
			notificationType: this.notificationType,
			subtype: this.subtype,
			transaction: this.transaction(),
			gracePeriodEndsAt: this.gracePeriodEndsAt,
		};
	}
}

export interface Harness {
	deps: ServiceDeps;
	verifier: FakeVerifier;
	provider: FakeProvider;
	storeVerifier: StoreVerifier | null;
	clock: { now: number };
	call(
		method: string,
		path: string,
		init?: { body?: string; headers?: Record<string, string>; clientKey?: string },
	): Promise<Response>;
}

export function harness(overrides: Partial<ServiceDeps> = {}): Harness {
	const verifier = new FakeVerifier();
	const provider = new FakeProvider();
	const clock = { now: 1_800_000_000_000 };
	const storeVerifier = new FakeStoreVerifier(clock);
	const deps: ServiceDeps = {
		store: freshStore(),
		verifier,
		provider,
		config: baseConfig(),
		storeVerifier,
		now: () => clock.now,
		...overrides,
	};
	return {
		deps,
		verifier,
		provider,
		storeVerifier: deps.storeVerifier,
		clock,
		call: (method, path, init = {}) =>
			handleRequest(
				new Request(`https://worker.test${path}`, {
					method,
					body: init.body,
					headers: init.headers,
				}),
				deps,
				init.clientKey ?? "client-a",
			),
	};
}

export async function enrollSession(h: Harness): Promise<string> {
	const challenge = (await (
		await h.call("POST", "/v1/session/challenge", { body: "{}" })
	).json()) as {
		challengeID: string;
	};
	const response = await h.call("POST", "/v1/session/enroll", {
		body: JSON.stringify({
			challengeID: challenge.challengeID,
			keyID: `key-${crypto.randomUUID()}`,
			attestationObject: base64Encode(new Uint8Array([9, 9])),
		}),
	});
	return ((await response.json()) as { sessionToken: string }).sessionToken;
}

export async function generateHeaders(h: Harness, token: string, body: string, key: string) {
	return signedHeaders(h, token, "/v1/generate", body, key, true);
}

/** Requests a challenge, optionally presenting the session it is issued to. */
export async function challenge(h: Harness, token?: string) {
	const headers: Record<string, string> =
		token === undefined ? {} : { Authorization: `Bearer ${token}` };
	const response = await h.call("POST", "/v1/session/challenge", { body: "{}", headers });
	return (await response.json()) as { challengeID: string; challenge: string; expiresAt: string };
}

/** Builds App Attest headers for any routed POST; the generation id doubles as the key for refunds. */
export async function signedHeaders(
	h: Harness,
	token: string,
	path: string,
	body: string,
	idempotencyKey: string,
	sendKeyHeader: boolean,
	preset?: { challengeID: string; challenge: string },
): Promise<Record<string, string>> {
	const challengeResponse = preset ?? (await challenge(h));
	const clientData = canonicalClientData({
		challenge: challengeResponse.challenge,
		challengeID: challengeResponse.challengeID,
		idempotencyKey,
		method: "POST",
		path,
		requestBodySHA256: base64URL(await sha256(new TextEncoder().encode(body))),
	});
	const headers: Record<string, string> = {
		Authorization: `Bearer ${token}`,
		"App-Attest-Challenge-ID": challengeResponse.challengeID,
		"App-Attest-Client-Data": base64Encode(new TextEncoder().encode(clientData)),
		"App-Attest-Assertion": base64Encode(new Uint8Array([7])),
	};
	if (sendKeyHeader) headers["Idempotency-Key"] = idempotencyKey;
	return headers;
}

export async function refund(h: Harness, token: string, generationID: string) {
	return h.call("POST", `/v1/generations/${generationID}/refund`, {
		headers: await signedHeaders(
			h,
			token,
			`/v1/generations/${generationID}/refund`,
			"",
			generationID,
			false,
		),
	});
}

export async function submitEntitlement(
	h: Harness,
	token: string,
	signedTransaction = "signed-transaction",
) {
	const body = JSON.stringify({ signedTransaction });
	return h.call("POST", "/v1/entitlement", {
		body,
		headers: await signedHeaders(h, token, "/v1/entitlement", body, "entitlement-key", true),
	});
}

export async function postNotification(h: Harness, signedPayload = "signed-payload") {
	return h.call("POST", "/v1/appstore/notifications", {
		body: JSON.stringify({ signedPayload }),
	});
}

export function generateBody(prompt = "make a harbor sword") {
	return JSON.stringify({ intentVersion: 1, profileID: PROFILE_ID, prompt });
}

export async function generate(h: Harness, token: string, key: string, prompt?: string) {
	const body = generateBody(prompt);
	return h.call("POST", "/v1/generate", {
		body,
		headers: await generateHeaders(h, token, body, key),
	});
}
