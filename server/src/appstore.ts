/**
 * App Store JWS verification for StoreKit 2 transactions and App Store Server
 * Notifications v2. Apple signs both the same way: an ES256 JWS whose x5c header
 * chains to an Apple root and whose leaf carries the App Store signing extension.
 * Everything here is public-key verification; no shared secret is involved.
 */
import { parseCert, pemToDer, verifyChain, buf, bytesEqual } from "./appattest/x509";
import type { Cert } from "./appattest/x509";
import { base64Decode } from "./encoding";

/** Apple's "App Store Server" leaf extension, required on every signing certificate. */
const APP_STORE_SIGNING_OID = "1.2.840.113635.100.6.11.1";

export interface StoreConfig {
	bundleID: string;
	productID: string;
	environment: "Sandbox" | "Production";
	/** PEM trust anchor; the receiver fails closed when this is absent. */
	rootCA: string;
}

export interface VerifiedTransaction {
	transactionID: string;
	originalTransactionID: string;
	bundleID: string;
	productID: string;
	environment: string;
	expiresAt: number | null;
	revoked: boolean;
	/** 4 means billing retry, the state Apple reports while a grace period runs. */
	expirationReason: number | null;
}

export interface VerifiedNotification {
	notificationType: string;
	subtype: string | null;
	transaction: VerifiedTransaction | null;
	/** From signedRenewalInfo; set while the subscription is in a billing grace period. */
	gracePeriodEndsAt: number | null;
}

/** The seam tests use to inject signed looking payloads without Apple certificates. */
export interface StoreVerifier {
	verifyTransaction(jws: string): Promise<VerifiedTransaction>;
	verifyNotification(jws: string): Promise<VerifiedNotification>;
}

function base64URLDecode(value: string): Uint8Array {
	const standard = value.replace(/-/g, "+").replace(/_/g, "/");
	const decoded = base64Decode(standard + "=".repeat((4 - (standard.length % 4)) % 4));
	if (decoded === null) throw new Error("invalid_jws_encoding");
	return decoded;
}

function objectValue(value: unknown): Record<string, unknown> {
	if (typeof value !== "object" || value === null || Array.isArray(value)) {
		throw new Error("invalid_jws_payload");
	}
	return value as Record<string, unknown>;
}

function stringField(payload: Record<string, unknown>, name: string): string {
	const value = payload[name];
	if (typeof value !== "string" || value.length === 0) throw new Error(`invalid_${name}`);
	return value;
}

function optionalNumber(payload: Record<string, unknown>, name: string): number | null {
	const value = payload[name];
	return typeof value === "number" && Number.isFinite(value) ? value : null;
}

export class AppleStoreVerifier implements StoreVerifier {
	constructor(private readonly config: StoreConfig) {}

	async verifyTransaction(jws: string): Promise<VerifiedTransaction> {
		const transaction = this.transaction(await this.verifyJWS(jws));
		this.requireBundleAndEnvironment(transaction);
		return transaction;
	}

	async verifyNotification(jws: string): Promise<VerifiedNotification> {
		const payload = await this.verifyJWS(jws);
		const notificationType = stringField(payload, "notificationType");
		const subtype = typeof payload.subtype === "string" ? payload.subtype : null;
		const data =
			typeof payload.data === "object" && payload.data !== null
				? (payload.data as Record<string, unknown>)
				: null;
		const signedTransaction =
			data && typeof data.signedTransactionInfo === "string" ? data.signedTransactionInfo : null;
		const signedRenewal =
			data && typeof data.signedRenewalInfo === "string" ? data.signedRenewalInfo : null;
		const transaction = signedTransaction
			? this.transaction(await this.verifyJWS(signedTransaction))
			: null;
		if (transaction) this.requireBundleAndEnvironment(transaction);
		let gracePeriodEndsAt: number | null = null;
		if (signedRenewal) {
			gracePeriodEndsAt = optionalNumber(
				await this.verifyJWS(signedRenewal),
				"gracePeriodExpiresDate",
			);
		}
		return { notificationType, subtype, transaction, gracePeriodEndsAt };
	}

	private requireBundleAndEnvironment(transaction: VerifiedTransaction): void {
		if (transaction.bundleID !== this.config.bundleID) throw new Error("unexpected_bundle");
		if (transaction.environment !== this.config.environment)
			throw new Error("unexpected_environment");
	}

	private transaction(payload: Record<string, unknown>): VerifiedTransaction {
		return {
			transactionID: stringField(payload, "transactionId"),
			originalTransactionID: stringField(payload, "originalTransactionId"),
			bundleID: stringField(payload, "bundleId"),
			productID: stringField(payload, "productId"),
			environment: stringField(payload, "environment"),
			expiresAt: optionalNumber(payload, "expiresDate"),
			revoked: optionalNumber(payload, "revocationDate") !== null,
			expirationReason: optionalNumber(payload, "expirationReason"),
		};
	}

	/** Verifies the x5c chain to the configured root and the ES256 signature over the JWS input. */
	private async verifyJWS(jws: string): Promise<Record<string, unknown>> {
		const parts = jws.split(".");
		if (parts.length !== 3) throw new Error("invalid_jws");
		const header = objectValue(JSON.parse(new TextDecoder().decode(base64URLDecode(parts[0]))));
		if (header.alg !== "ES256" || !Array.isArray(header.x5c) || header.x5c.length === 0) {
			throw new Error("invalid_jws_header");
		}
		const root = parseCert(pemToDer(this.config.rootCA));
		const chain: Cert[] = [];
		for (const entry of header.x5c) {
			if (typeof entry !== "string") throw new Error("invalid_jws_header");
			const der = base64Decode(entry);
			if (der === null) throw new Error("invalid_jws_header");
			chain.push(parseCert(der));
		}
		// Apple sometimes includes the root in x5c; verifyChain expects it only as the anchor.
		const withoutRoot = chain.filter((cert) => !bytesEqual(cert.subject, root.subject));
		await verifyChain(withoutRoot, root, Date.now(), "invalid_certificate_chain");
		const leaf = withoutRoot[0];
		if (!leaf.extensions.has(APP_STORE_SIGNING_OID)) throw new Error("unexpected_signer");
		const signature = base64URLDecode(parts[2]);
		if (signature.length !== 64) throw new Error("invalid_jws_signature");
		const key = await crypto.subtle.importKey(
			"spki",
			buf(leaf.spki),
			{ name: "ECDSA", namedCurve: "P-256" },
			false,
			["verify"],
		);
		const signed = new TextEncoder().encode(`${parts[0]}.${parts[1]}`);
		const verified = await crypto.subtle.verify(
			{ name: "ECDSA", hash: "SHA-256" },
			key,
			buf(signature),
			buf(signed),
		);
		if (!verified) throw new Error("invalid_jws_signature");
		return objectValue(JSON.parse(new TextDecoder().decode(base64URLDecode(parts[1]))));
	}
}
