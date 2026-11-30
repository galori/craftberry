import { describe, expect, it } from "vite-plus/test";
import { AppleStoreVerifier } from "../src/appstore";
import {
	baseConfig,
	enrollSession,
	generate,
	harness,
	postNotification,
	PRO_PRODUCT_ID,
	refund,
	submitEntitlement,
} from "./helpers";
import type { FakeStoreVerifier } from "./helpers";

/** Every helper call below also asks for one App Attest challenge. */
const MINUTE = 61_000;

describe("free craft allowance", () => {
	it("counts five free crafts, then refuses the sixth before the provider", async () => {
		const h = harness();
		const token = await enrollSession(h);
		for (let i = 0; i < 5; i++) {
			const response = await generate(h, token, `craft-${i}`);
			expect(response.status).toBe(200);
			expect(await response.json()).toMatchObject({
				freeCraftsRemaining: 4 - i,
				isPro: false,
			});
		}
		// Same minute as the fifth craft: the gate wins over the 5-per-minute rate limit.
		const gate = await generate(h, token, "craft-5");
		expect(gate.status).toBe(402);
		expect(await gate.json()).toEqual({
			error: "payment_required",
			freeCraftsRemaining: 0,
			isPro: false,
		});
		expect(h.provider.calls).toBe(5);
	});

	it("does not spend a craft on an unsupported outcome", async () => {
		const h = harness();
		const token = await enrollSession(h);
		h.provider.generateIntent = async () =>
			JSON.stringify({ schemaVersion: 1, outcome: "unsupported", message: "No" });
		const response = await generate(h, token, "unsupported");
		expect(response.status).toBe(200);
		expect(await response.json()).toMatchObject({ freeCraftsRemaining: 5, isPro: false });
	});
});

describe("refund", () => {
	it("refunds each generation once and lets the craft be spent again", async () => {
		const h = harness();
		const token = await enrollSession(h);
		const first = await generate(h, token, "craft-0");
		const created = (await first.json()) as { generationID: string; freeCraftsRemaining: number };
		expect(created).toMatchObject({ generationID: "craft-0", freeCraftsRemaining: 4 });

		const refunded = await refund(h, token, created.generationID);
		expect(refunded.status).toBe(200);
		expect(await refunded.json()).toMatchObject({ refunded: true, freeCraftsRemaining: 5 });

		const repeat = await refund(h, token, created.generationID);
		expect(await repeat.json()).toMatchObject({ refunded: false, freeCraftsRemaining: 5 });

		const respent = await generate(h, token, "craft-1");
		expect(await respent.json()).toMatchObject({ freeCraftsRemaining: 4 });
	});

	it("answers 404 for a generation this installation never completed", async () => {
		const h = harness();
		const token = await enrollSession(h);
		const response = await refund(h, token, "unknown-generation");
		expect(response.status).toBe(404);
		expect(await response.json()).toEqual({ error: "generation_not_found" });
	});
});

describe("entitlement", () => {
	it("never gates an active Pro installation or counts its craft", async () => {
		const h = harness();
		const token = await enrollSession(h);
		const entitlement = await submitEntitlement(h, token);
		expect(entitlement.status).toBe(200);
		expect(await entitlement.json()).toMatchObject({ isPro: true, freeCraftsRemaining: 5 });

		const response = await generate(h, token, "pro-craft");
		expect(response.status).toBe(200);
		expect(await response.json()).toMatchObject({ isPro: true, freeCraftsRemaining: 5 });
	});

	it("returns a lapsed Pro installation to zero remaining", async () => {
		const h = harness();
		const token = await enrollSession(h);
		(h.storeVerifier as FakeStoreVerifier).expiresInMs = 60_000;
		expect((await submitEntitlement(h, token)).status).toBe(200);

		h.clock.now += MINUTE;
		const blocked = await generate(h, token, "after-lapse");
		expect(blocked.status).toBe(402);
		expect(await blocked.json()).toMatchObject({
			error: "payment_required",
			freeCraftsRemaining: 0,
		});
		expect(h.provider.calls).toBe(0);
	});

	it("refuses a JWS the verifier does not accept", async () => {
		const h = harness();
		const token = await enrollSession(h);
		(h.storeVerifier as FakeStoreVerifier).transactionError = new Error("invalid_signature");
		const response = await submitEntitlement(h, token);
		expect(response.status).toBe(401);
		expect(await response.json()).toEqual({ error: "unauthorized" });
	});

	it("rejects a transaction for another product", async () => {
		const h = harness();
		const token = await enrollSession(h);
		(h.storeVerifier as FakeStoreVerifier).productID = "com.craftberry.app.other";
		const response = await submitEntitlement(h, token);
		expect(response.status).toBe(400);
		expect(await response.json()).toEqual({ error: "invalid_transaction" });
	});

	it("does not zero a fresh installation that posts an already expired transaction", async () => {
		const h = harness();
		const token = await enrollSession(h);
		(h.storeVerifier as FakeStoreVerifier).expiresInMs = -1_000;
		const entitlement = await submitEntitlement(h, token);
		expect(await entitlement.json()).toMatchObject({ isPro: false, freeCraftsRemaining: 5 });

		const response = await generate(h, token, "still-free");
		expect(response.status).toBe(200);
		expect(await response.json()).toMatchObject({ freeCraftsRemaining: 4 });
	});

	it("the real verifier rejects a malformed JWS", async () => {
		const config = baseConfig().store;
		if (config === null) throw new Error("expected a store config");
		const verifier = new AppleStoreVerifier(config);
		await expect(verifier.verifyTransaction("not.a.jws")).rejects.toThrow();
		await expect(verifier.verifyTransaction("nope")).rejects.toThrow();
		await expect(verifier.verifyNotification("nope")).rejects.toThrow();
	});
});

describe("App Store Server Notifications v2", () => {
	it("answers 503 when verification is not configured", async () => {
		const h = harness({ storeVerifier: null, config: { ...baseConfig(), store: null } });
		const response = await postNotification(h);
		expect(response.status).toBe(503);
		expect(await response.json()).toEqual({ error: "notifications_not_configured" });
	});

	it("refuses a notification the verifier does not accept", async () => {
		const h = harness();
		(h.storeVerifier as FakeStoreVerifier).notificationError = new Error("invalid_signature");
		const response = await postNotification(h);
		expect(response.status).toBe(401);
		expect(await response.json()).toEqual({ error: "unauthorized" });
	});

	it("ends Pro on expiry", async () => {
		const h = harness();
		const token = await enrollSession(h);
		await submitEntitlement(h, token);
		(h.storeVerifier as FakeStoreVerifier).notificationType = "EXPIRED";
		expect((await postNotification(h)).status).toBe(200);

		const blocked = await generate(h, token, "expired");
		expect(blocked.status).toBe(402);
		expect(await blocked.json()).toMatchObject({ freeCraftsRemaining: 0, isPro: false });
	});

	it("ends Pro on a refund", async () => {
		const h = harness();
		const token = await enrollSession(h);
		await submitEntitlement(h, token);
		(h.storeVerifier as FakeStoreVerifier).notificationType = "REFUND";
		expect((await postNotification(h)).status).toBe(200);

		const blocked = await generate(h, token, "refunded-subscription");
		expect(blocked.status).toBe(402);
		expect(await blocked.json()).toMatchObject({ freeCraftsRemaining: 0, isPro: false });
	});

	it("keeps Pro through a grace period, even when the notice arrives before the app posts", async () => {
		const h = harness();
		const token = await enrollSession(h);
		const fake = h.storeVerifier as FakeStoreVerifier;
		fake.expiresInMs = -1_000;
		fake.notificationType = "DID_FAIL_TO_RENEW";
		fake.subtype = "GRACE_PERIOD";
		fake.gracePeriodEndsAt = h.clock.now + 3_600_000;
		expect((await postNotification(h)).status).toBe(200);

		// The app's own post carries the expired transaction; the stored grace still wins.
		const entitlement = await submitEntitlement(h, token);
		expect(await entitlement.json()).toMatchObject({ isPro: true });
		const charged = await generate(h, token, "grace-craft");
		expect(charged.status).toBe(200);
		expect(await charged.json()).toMatchObject({ isPro: true });

		h.clock.now += 3_600_001;
		const blocked = await generate(h, token, "grace-over");
		expect(blocked.status).toBe(402);
		expect(await blocked.json()).toMatchObject({ freeCraftsRemaining: 0 });
	});

	it("ignores a notification for another product", async () => {
		const h = harness();
		(h.storeVerifier as FakeStoreVerifier).productID = "com.craftberry.app.other";
		expect((await postNotification(h)).status).toBe(200);
	});
});

describe("product identifiers", () => {
	it("uses the Craftberry Pro product id in the fixture config", () => {
		expect(baseConfig().store?.productID).toBe(PRO_PRODUCT_ID);
	});
});
