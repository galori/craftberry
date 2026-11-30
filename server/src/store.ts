import { DurableObject } from "cloudflare:workers";

export type AppAttestEnvironment = "development" | "production";
export type QuotaWindow = "minute" | "hour" | "day";

export interface QuotaPolicy {
	perMinute: number;
	perHour: number;
	perDay: number;
}

export const DEFAULT_QUOTA: QuotaPolicy = { perMinute: 5, perHour: 10, perDay: 30 };
export const QUOTA_RETRY_AFTER: Record<QuotaWindow, number> = {
	minute: 60,
	hour: 3_600,
	day: 86_400,
};

/** A provider call that has not finished within this time is treated as abandoned and may be retried. */
export const PROCESSING_TIMEOUT_MS = 120_000;
const DAY_MS = 86_400_000;
/** A session token is valid for 30 days; after that the app re-enrolls. */
export const SESSION_TTL_MS = 30 * DAY_MS;
/** Rate-limit rows only matter for the 1-minute window; older rows are swept. */
export const RATE_LIMIT_RETENTION_MS = 60_000;
/** How often the sweep runs while the store has seen traffic. */
export const RATE_LIMIT_PURGE_INTERVAL_MS = 3_600_000;
/** shortcut: fixed per-client challenge cap, tune when real traffic shows the right number. */
export const CHALLENGE_RATE_LIMIT_PER_MINUTE = 30;
/** shortcut: fixed per-client enroll cap, tune when real traffic shows the right number. */
export const ENROLL_RATE_LIMIT_PER_MINUTE = 10;
const MAX_OUTSTANDING_CHALLENGES = 20_000;

export interface Credential {
	keyID: string;
	publicKeyDer: Uint8Array;
	appId: string;
	environment: AppAttestEnvironment;
	counter: number;
}

export interface Registration {
	challengeID: string;
	installationID: string;
	keyID: string;
	publicKeyDer: Uint8Array;
	receipt: Uint8Array;
	appId: string;
	environment: AppAttestEnvironment;
	counter: number;
	tokenDigest: Uint8Array;
	now: number;
}

export type Reservation =
	| { kind: "reserved"; reservationID: string }
	| { kind: "replay"; response: string }
	| { kind: "inProgress" }
	| { kind: "idempotencyConflict" }
	| { kind: "limited"; window: QuotaWindow }
	| { kind: "paymentRequired" };

/** Free crafts per installation. The server is the authority; the app only displays this. */
export const FREE_CRAFT_ALLOWANCE = 5;

export interface Allowance {
	freeCraftsUsed: number;
	proUntil: number | null;
	isPro: boolean;
	remaining: number;
}

export interface GenerationCompletion {
	completed: boolean;
	allowance: Allowance;
}

export type RefundOutcome =
	| { kind: "refunded"; allowance: Allowance }
	| { kind: "alreadyRefunded"; allowance: Allowance }
	| { kind: "notCharged"; allowance: Allowance }
	| { kind: "notFound" };

/** A signed App Store event reduced to what the allowance store needs. */
export type SubscriptionUpdate =
	| { kind: "grant"; proUntil: number }
	| { kind: "expire" }
	| { kind: "refund" }
	| { kind: "restore"; proUntil: number | null }
	| { kind: "none" };

export type ChallengeResult = "ok" | "rate_limited" | "full";

const SCHEMA = [
	`CREATE TABLE IF NOT EXISTS challenges (
		challenge_id TEXT PRIMARY KEY NOT NULL,
		challenge BLOB NOT NULL,
		expires_at INTEGER NOT NULL,
		installation_id TEXT,
		client_key TEXT
	)`,
	`CREATE TABLE IF NOT EXISTS challenge_requests (
		client_key TEXT NOT NULL,
		occurred_at INTEGER NOT NULL
	)`,
	`CREATE INDEX IF NOT EXISTS challenge_requests_client ON challenge_requests(client_key, occurred_at)`,
	`CREATE TABLE IF NOT EXISTS installations (
		installation_id TEXT PRIMARY KEY NOT NULL,
		key_id TEXT UNIQUE NOT NULL,
		public_key BLOB NOT NULL,
		app_identifier TEXT NOT NULL,
		environment TEXT NOT NULL,
		enrolled_at INTEGER NOT NULL,
		attestation_receipt BLOB,
		assertion_counter INTEGER NOT NULL DEFAULT 0
	)`,
	`CREATE TABLE IF NOT EXISTS sessions (
		token_digest BLOB PRIMARY KEY NOT NULL,
		installation_id TEXT NOT NULL REFERENCES installations(installation_id),
		created_at INTEGER NOT NULL
	)`,
	`CREATE TABLE IF NOT EXISTS generation_events (
		installation_id TEXT NOT NULL REFERENCES installations(installation_id),
		idempotency_key TEXT NOT NULL,
		request_fingerprint TEXT NOT NULL,
		occurred_at INTEGER NOT NULL,
		updated_at INTEGER NOT NULL,
		state TEXT NOT NULL,
		response TEXT,
		reservation_id TEXT,
		PRIMARY KEY (installation_id, idempotency_key)
	)`,
	`CREATE TABLE IF NOT EXISTS quota_events (
		event_id INTEGER PRIMARY KEY AUTOINCREMENT,
		installation_id TEXT NOT NULL REFERENCES installations(installation_id),
		idempotency_key TEXT NOT NULL,
		occurred_at INTEGER NOT NULL
	)`,
	`CREATE INDEX IF NOT EXISTS quota_events_install_time ON quota_events(installation_id, occurred_at)`,
	`CREATE TABLE IF NOT EXISTS allowances (
		installation_id TEXT PRIMARY KEY NOT NULL REFERENCES installations(installation_id),
		free_crafts_used INTEGER NOT NULL DEFAULT 0,
		pro_until INTEGER
	)`,
	`CREATE TABLE IF NOT EXISTS generation_allowance (
		installation_id TEXT NOT NULL REFERENCES installations(installation_id),
		generation_id TEXT NOT NULL,
		charged INTEGER NOT NULL DEFAULT 0,
		refunded INTEGER NOT NULL DEFAULT 0,
		occurred_at INTEGER NOT NULL,
		PRIMARY KEY (installation_id, generation_id)
	)`,
	`CREATE TABLE IF NOT EXISTS app_store_subscriptions (
		original_transaction_id TEXT PRIMARY KEY NOT NULL,
		installation_id TEXT,
		product_id TEXT NOT NULL,
		pro_until INTEGER,
		refunded INTEGER NOT NULL DEFAULT 0,
		updated_at INTEGER NOT NULL
	)`,
];

function bytes(value: unknown): Uint8Array {
	return new Uint8Array(value as ArrayBuffer);
}

/**
 * One Durable Object instance holds all state, so every method below runs to completion
 * before another request touches the database (no awaits inside a method). That gives the
 * same single-writer guarantee the Swift store got from a process lock plus BEGIN IMMEDIATE.
 */
export class GenerationStore extends DurableObject<Env> {
	private readonly sql: SqlStorage;

	constructor(ctx: DurableObjectState, env: Env) {
		super(ctx, env);
		this.sql = ctx.storage.sql;
		for (const statement of SCHEMA) this.sql.exec(statement);
		this.migrate();
	}

	/** Adds columns that predate the stored table; DO SQLite has no ADD COLUMN IF NOT EXISTS. */
	private migrate(): void {
		const columns = new Set(
			this.sql
				.exec("PRAGMA table_info(challenges)")
				.toArray()
				.map((row) => row.name as string),
		);
		if (!columns.has("installation_id")) {
			this.sql.exec("ALTER TABLE challenges ADD COLUMN installation_id TEXT");
		}
		if (!columns.has("client_key")) {
			this.sql.exec("ALTER TABLE challenges ADD COLUMN client_key TEXT");
		}
	}

	/** Arms one sweep so rows for clients that stopped calling are removed without traffic. */
	private scheduleRateLimitPurge(): void {
		if (this.ctx.storage.getAlarm() !== null) return;
		// Best effort: the per-request sweep still bounds the table if an alarm cannot be armed.
		void this.ctx.storage.setAlarm(Date.now() + RATE_LIMIT_PURGE_INTERVAL_MS).catch(() => {});
	}

	async alarm(): Promise<void> {
		const now = Date.now();
		this.purgeRateLimitRows(now - RATE_LIMIT_RETENTION_MS);
		this.sql.exec("DELETE FROM sessions WHERE created_at <= ?", now - SESSION_TTL_MS);
		const remaining = this.sql.exec("SELECT COUNT(*) AS n FROM challenge_requests").one()
			.n as number;
		if (remaining > 0) await this.ctx.storage.setAlarm(now + RATE_LIMIT_PURGE_INTERVAL_MS);
	}

	/** Removes rate-limit rows at or before `before` and returns how many went. */
	purgeRateLimitRows(before: number): number {
		return this.sql.exec("DELETE FROM challenge_requests WHERE occurred_at <= ?", before)
			.rowsWritten;
	}

	createChallenge(input: {
		id: string;
		challenge: Uint8Array;
		expiresAt: number;
		now: number;
		clientKey: string;
		installationID: string | null;
	}): ChallengeResult {
		this.scheduleRateLimitPurge();
		return this.ctx.storage.transactionSync(() => {
			this.sql.exec("DELETE FROM challenges WHERE expires_at <= ?", input.now);
			this.purgeRateLimitRows(input.now - RATE_LIMIT_RETENTION_MS);
			const recent = this.sql
				.exec("SELECT COUNT(*) AS n FROM challenge_requests WHERE client_key = ?", input.clientKey)
				.one().n as number;
			if (recent >= CHALLENGE_RATE_LIMIT_PER_MINUTE) return "rate_limited";
			const outstanding = this.sql.exec("SELECT COUNT(*) AS n FROM challenges").one().n as number;
			if (outstanding >= MAX_OUTSTANDING_CHALLENGES) return "full";
			this.sql.exec(
				"INSERT INTO challenge_requests(client_key, occurred_at) VALUES(?, ?)",
				input.clientKey,
				input.now,
			);
			this.sql.exec(
				"INSERT INTO challenges(challenge_id, challenge, expires_at, installation_id, client_key) VALUES(?, ?, ?, ?, ?)",
				input.id,
				input.challenge,
				input.expiresAt,
				input.installationID,
				input.clientKey,
			);
			return "ok";
		});
	}

	/** Counts an enroll attempt for this client (shares the 1-minute window table) and says whether it may proceed. */
	allowEnroll(clientKey: string, now: number): boolean {
		this.scheduleRateLimitPurge();
		return this.ctx.storage.transactionSync(() => {
			this.purgeRateLimitRows(now - RATE_LIMIT_RETENTION_MS);
			const key = `enroll:${clientKey}`;
			const recent = this.sql
				.exec("SELECT COUNT(*) AS n FROM challenge_requests WHERE client_key = ?", key)
				.one().n as number;
			if (recent >= ENROLL_RATE_LIMIT_PER_MINUTE) return false;
			this.sql.exec(
				"INSERT INTO challenge_requests(client_key, occurred_at) VALUES(?, ?)",
				key,
				now,
			);
			return true;
		});
	}

	deleteChallenge(id: string): void {
		this.sql.exec("DELETE FROM challenges WHERE challenge_id = ?", id);
	}

	getChallenge(
		id: string,
		now: number,
	): {
		challenge: Uint8Array;
		expiresAt: number;
		installationID: string | null;
		clientKey: string | null;
	} | null {
		const rows = this.sql
			.exec(
				"SELECT challenge, expires_at, installation_id, client_key FROM challenges WHERE challenge_id = ? AND expires_at > ?",
				id,
				now,
			)
			.toArray();
		if (rows.length === 0) return null;
		const row = rows[0];
		return {
			challenge: bytes(row.challenge),
			expiresAt: row.expires_at as number,
			installationID: (row.installation_id as string | null) ?? null,
			clientKey: (row.client_key as string | null) ?? null,
		};
	}

	registerInstallation(input: Registration): boolean {
		return this.ctx.storage.transactionSync(() => {
			const challenge = this.sql
				.exec(
					"SELECT 1 FROM challenges WHERE challenge_id = ? AND expires_at > ?",
					input.challengeID,
					input.now,
				)
				.toArray();
			if (challenge.length === 0) return false;
			const key = this.sql
				.exec("SELECT 1 FROM installations WHERE key_id = ?", input.keyID)
				.toArray();
			if (key.length > 0) return false;
			this.sql.exec(
				"INSERT INTO installations(installation_id, key_id, public_key, app_identifier, environment, enrolled_at, attestation_receipt, assertion_counter) VALUES(?, ?, ?, ?, ?, ?, ?, ?)",
				input.installationID,
				input.keyID,
				input.publicKeyDer,
				input.appId,
				input.environment,
				input.now,
				input.receipt,
				input.counter,
			);
			this.sql.exec(
				"INSERT INTO sessions(token_digest, installation_id, created_at) VALUES(?, ?, ?)",
				input.tokenDigest,
				input.installationID,
				input.now,
			);
			this.sql.exec("DELETE FROM challenges WHERE challenge_id = ?", input.challengeID);
			return true;
		});
	}

	installationForToken(digest: Uint8Array, now: number): string | null {
		const rows = this.sql
			.exec("SELECT installation_id, created_at FROM sessions WHERE token_digest = ?", digest)
			.toArray();
		if (rows.length === 0) return null;
		if ((rows[0].created_at as number) <= now - SESSION_TTL_MS) {
			this.sql.exec("DELETE FROM sessions WHERE token_digest = ?", digest);
			return null;
		}
		return rows[0].installation_id as string;
	}

	credential(installationID: string): Credential | null {
		const rows = this.sql
			.exec(
				"SELECT key_id, public_key, app_identifier, environment, assertion_counter FROM installations WHERE installation_id = ?",
				installationID,
			)
			.toArray();
		if (rows.length === 0) return null;
		const row = rows[0];
		return {
			keyID: row.key_id as string,
			publicKeyDer: bytes(row.public_key),
			appId: row.app_identifier as string,
			environment: row.environment as AppAttestEnvironment,
			counter: row.assertion_counter as number,
		};
	}

	/**
	 * Consumes the assertion challenge and advances the counter in one step, or changes nothing.
	 * The challenge must belong to the same client, and to the same installation when it was
	 * issued to one, so a challenge leaked to another client cannot be spent.
	 */
	consumeAssertion(input: {
		challengeID: string;
		installationID: string;
		clientKey: string;
		expectedCounter: number;
		newCounter: number;
		now: number;
	}): boolean {
		return this.ctx.storage.transactionSync(() => {
			const challenge = this.sql
				.exec(
					"SELECT installation_id, client_key FROM challenges WHERE challenge_id = ? AND expires_at > ?",
					input.challengeID,
					input.now,
				)
				.toArray();
			if (challenge.length === 0) return false;
			const boundClient = challenge[0].client_key as string | null;
			const boundInstallation = challenge[0].installation_id as string | null;
			if (boundClient !== null && boundClient !== input.clientKey) return false;
			if (boundInstallation !== null && boundInstallation !== input.installationID) return false;
			const updated = this.sql.exec(
				"UPDATE installations SET assertion_counter = ? WHERE installation_id = ? AND assertion_counter = ? AND assertion_counter < ?",
				input.newCounter,
				input.installationID,
				input.expectedCounter,
				input.newCounter,
			);
			if (updated.rowsWritten !== 1) return false;
			this.sql.exec("DELETE FROM challenges WHERE challenge_id = ?", input.challengeID);
			return true;
		});
	}

	reserveGeneration(input: {
		installationID: string;
		idempotencyKey: string;
		fingerprint: string;
		now: number;
		quota: QuotaPolicy;
	}): Reservation {
		return this.ctx.storage.transactionSync((): Reservation => {
			const { installationID: id, idempotencyKey: key, now, quota } = input;
			this.sql.exec(
				"DELETE FROM generation_events WHERE installation_id = ? AND updated_at <= ?",
				id,
				now - DAY_MS,
			);
			this.sql.exec(
				"DELETE FROM quota_events WHERE installation_id = ? AND occurred_at <= ?",
				id,
				now - DAY_MS,
			);

			const existing = this.sql
				.exec(
					"SELECT request_fingerprint, state, response, updated_at FROM generation_events WHERE installation_id = ? AND idempotency_key = ?",
					id,
					key,
				)
				.toArray();
			const isRetry = existing.length > 0;
			if (isRetry) {
				const row = existing[0];
				if (row.request_fingerprint !== input.fingerprint) return { kind: "idempotencyConflict" };
				if (row.state === "completed") return { kind: "replay", response: row.response as string };
				if (
					row.state === "processing" &&
					(row.updated_at as number) > now - PROCESSING_TIMEOUT_MS
				) {
					return { kind: "inProgress" };
				}
			}

			// Enforced here, after authentication, so the paid gate cannot be bypassed by the app.
			// Checked before the rate limit so a user at 0 gets the paywall, not a retry timer.
			const allowance = this.allowanceRow(id, now);
			if (!allowance.isPro && allowance.remaining <= 0) return { kind: "paymentRequired" };

			const count = (since: number) =>
				this.sql
					.exec(
						"SELECT COUNT(*) AS n FROM quota_events WHERE installation_id = ? AND occurred_at > ?",
						id,
						since,
					)
					.one().n as number;
			if (count(now - 60_000) >= quota.perMinute) return { kind: "limited", window: "minute" };
			if (count(now - 3_600_000) >= quota.perHour) return { kind: "limited", window: "hour" };
			if (count(now - DAY_MS) >= quota.perDay) return { kind: "limited", window: "day" };

			const reservationID = crypto.randomUUID();
			if (isRetry) {
				this.sql.exec(
					"UPDATE generation_events SET state = 'processing', updated_at = ?, reservation_id = ? WHERE installation_id = ? AND idempotency_key = ?",
					now,
					reservationID,
					id,
					key,
				);
			} else {
				this.sql.exec(
					"INSERT INTO generation_events(installation_id, idempotency_key, request_fingerprint, occurred_at, updated_at, state, response, reservation_id) VALUES(?, ?, ?, ?, ?, 'processing', NULL, ?)",
					id,
					key,
					input.fingerprint,
					now,
					now,
					reservationID,
				);
			}
			this.sql.exec(
				"INSERT INTO quota_events(installation_id, idempotency_key, occurred_at) VALUES(?, ?, ?)",
				id,
				key,
				now,
			);
			return { kind: "reserved", reservationID };
		});
	}

	completeGeneration(input: {
		installationID: string;
		idempotencyKey: string;
		reservationID: string;
		response: string;
		now: number;
		charge: boolean;
	}): GenerationCompletion {
		return this.ctx.storage.transactionSync((): GenerationCompletion => {
			const result = this.sql.exec(
				"UPDATE generation_events SET state = 'completed', response = ?, updated_at = ? WHERE installation_id = ? AND idempotency_key = ? AND reservation_id = ? AND state = 'processing'",
				input.response,
				input.now,
				input.installationID,
				input.idempotencyKey,
				input.reservationID,
			);
			if (result.rowsWritten !== 1) {
				return { completed: false, allowance: this.allowanceRow(input.installationID, input.now) };
			}
			const before = this.allowanceRow(input.installationID, input.now);
			const charged = input.charge && !before.isPro ? 1 : 0;
			this.sql.exec(
				"INSERT OR IGNORE INTO generation_allowance(installation_id, generation_id, charged, refunded, occurred_at) VALUES(?, ?, ?, 0, ?)",
				input.installationID,
				input.idempotencyKey,
				charged,
				input.now,
			);
			if (charged === 1) {
				this.sql.exec(
					"UPDATE allowances SET free_crafts_used = free_crafts_used + 1 WHERE installation_id = ?",
					input.installationID,
				);
			}
			return {
				completed: true,
				allowance: this.allowanceRow(input.installationID, input.now),
			};
		});
	}

	/** Current allowance, lazily ending a lapsed Pro period before it is read. */
	allowance(installationID: string, now: number): Allowance {
		return this.ctx.storage.transactionSync(() => this.allowanceRow(installationID, now));
	}

	/**
	 * Refunds one generation at most once. Only a generation that spent a free craft
	 * decrements the counter; a Pro generation is marked refunded without a change.
	 */
	refundGeneration(input: {
		installationID: string;
		generationID: string;
		now: number;
	}): RefundOutcome {
		return this.ctx.storage.transactionSync((): RefundOutcome => {
			const rows = this.sql
				.exec(
					"SELECT charged, refunded FROM generation_allowance WHERE installation_id = ? AND generation_id = ?",
					input.installationID,
					input.generationID,
				)
				.toArray();
			if (rows.length === 0) return { kind: "notFound" };
			const charged = rows[0].charged as number;
			if ((rows[0].refunded as number) === 1) {
				return {
					kind: "alreadyRefunded",
					allowance: this.allowanceRow(input.installationID, input.now),
				};
			}
			this.sql.exec(
				"UPDATE generation_allowance SET refunded = 1 WHERE installation_id = ? AND generation_id = ?",
				input.installationID,
				input.generationID,
			);
			if (charged === 1) {
				this.sql.exec(
					"UPDATE allowances SET free_crafts_used = MAX(0, free_crafts_used - 1) WHERE installation_id = ?",
					input.installationID,
				);
			}
			const allowance = this.allowanceRow(input.installationID, input.now);
			return { kind: charged === 1 ? "refunded" : "notCharged", allowance };
		});
	}

	/**
	 * Applies a signed App Store event. The row is kept even before an installation is
	 * bound, so a notification that arrives before the first entitlement post is not lost.
	 */
	applySubscriptionUpdate(input: {
		originalTransactionID: string;
		installationID: string | null;
		productID: string;
		update: SubscriptionUpdate;
		now: number;
	}): Allowance | null {
		return this.ctx.storage.transactionSync((): Allowance | null => {
			const rows = this.sql
				.exec(
					"SELECT installation_id, pro_until, refunded FROM app_store_subscriptions WHERE original_transaction_id = ?",
					input.originalTransactionID,
				)
				.toArray();
			const existing = rows[0];
			const installationID =
				input.installationID ?? (existing ? (existing.installation_id as string | null) : null);
			let proUntil = existing ? (existing.pro_until as number | null) : null;
			let refunded = existing ? (existing.refunded as number) : 0;
			switch (input.update.kind) {
				case "grant":
					if (refunded === 0) proUntil = Math.max(proUntil ?? 0, input.update.proUntil);
					break;
				case "expire":
					proUntil = input.now;
					break;
				case "refund":
					proUntil = input.now;
					refunded = 1;
					break;
				case "restore":
					refunded = 0;
					if (input.update.proUntil !== null) {
						proUntil = Math.max(proUntil ?? 0, input.update.proUntil);
					}
					break;
				case "none":
					break;
			}
			this.sql.exec(
				`INSERT INTO app_store_subscriptions(original_transaction_id, installation_id, product_id, pro_until, refunded, updated_at)
				 VALUES(?, ?, ?, ?, ?, ?)
				 ON CONFLICT(original_transaction_id) DO UPDATE SET
					installation_id = excluded.installation_id,
					product_id = excluded.product_id,
					pro_until = excluded.pro_until,
					refunded = excluded.refunded,
					updated_at = excluded.updated_at`,
				input.originalTransactionID,
				installationID,
				input.productID,
				proUntil,
				refunded,
				input.now,
			);
			if (installationID === null) return null;
			return this.syncAllowance(installationID, proUntil, refunded, input.now);
		});
	}

	/**
	 * Reads the allowance inside an open transaction and ends a pro_until that has passed.
	 * A lapse leaves the user on the free tier with 0 left, as the design requires.
	 */
	private allowanceRow(installationID: string, now: number): Allowance {
		this.sql.exec(
			"INSERT OR IGNORE INTO allowances(installation_id, free_crafts_used, pro_until) VALUES(?, 0, NULL)",
			installationID,
		);
		const row = this.sql
			.exec(
				"SELECT free_crafts_used, pro_until FROM allowances WHERE installation_id = ?",
				installationID,
			)
			.one();
		let used = row.free_crafts_used as number;
		let proUntil = row.pro_until as number | null;
		if (proUntil !== null && proUntil <= now) {
			used = FREE_CRAFT_ALLOWANCE;
			proUntil = null;
			this.sql.exec(
				"UPDATE allowances SET free_crafts_used = ?, pro_until = NULL WHERE installation_id = ?",
				used,
				installationID,
			);
		}
		return {
			freeCraftsUsed: used,
			proUntil,
			isPro: proUntil !== null,
			remaining: Math.max(0, FREE_CRAFT_ALLOWANCE - used),
		};
	}

	private syncAllowance(
		installationID: string,
		proUntil: number | null,
		refunded: number,
		now: number,
	): Allowance {
		this.sql.exec(
			"INSERT OR IGNORE INTO allowances(installation_id, free_crafts_used, pro_until) VALUES(?, 0, NULL)",
			installationID,
		);
		const current = this.allowanceRow(installationID, now);
		if (refunded === 1 || proUntil === null || proUntil <= now) {
			// A subscription that actually lapsed leaves 0 free crafts. A free installation
			// that merely posts an old expired transaction keeps what it had.
			const used = current.isPro ? FREE_CRAFT_ALLOWANCE : current.freeCraftsUsed;
			this.sql.exec(
				"UPDATE allowances SET free_crafts_used = ?, pro_until = NULL WHERE installation_id = ?",
				used,
				installationID,
			);
		} else {
			this.sql.exec(
				"UPDATE allowances SET pro_until = MAX(COALESCE(pro_until, 0), ?) WHERE installation_id = ?",
				proUntil,
				installationID,
			);
		}
		return this.allowanceRow(installationID, now);
	}

	markGenerationRetryable(input: {
		installationID: string;
		idempotencyKey: string;
		reservationID: string;
		now: number;
	}): boolean {
		const result = this.sql.exec(
			"UPDATE generation_events SET state = 'retryable', updated_at = ?, reservation_id = NULL WHERE installation_id = ? AND idempotency_key = ? AND reservation_id = ? AND state = 'processing'",
			input.now,
			input.installationID,
			input.idempotencyKey,
			input.reservationID,
		);
		return result.rowsWritten === 1;
	}
}

/** The generated Env types do not carry the class, so the stub type is restored here. */
export function storeStub(env: Env, name: string): DurableObjectStub<GenerationStore> {
	return env.STORE.get(env.STORE.idFromName(name)) as unknown as DurableObjectStub<GenerationStore>;
}
