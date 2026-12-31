import { setTimeout } from "node:timers/promises";
import { createRemoteJWKSet, errors, type JWTPayload, jwtVerify } from "jose";
import { requireEnvironment } from "../infrastructure/environment.ts";
import { auth } from "./auth.ts";

const accountURL = new URL("/v1/users/me", requireEnvironment("API_URL"));

const appleKeys = createRemoteJWKSet(
	new URL("https://appleid.apple.com/auth/keys"),
);

const verificationOptions = {
	algorithms: ["RS256"],
	issuer: "https://appleid.apple.com",
	// Apple does not document which of the two it sends for a sign-in in the browser
	audience: [
		requireEnvironment("APPLE_BUNDLE_IDENTIFIER"),
		requireEnvironment("APPLE_SERVICES_ID"),
	],
};

// jose reports these when Apple's keys cannot be fetched, they say nothing about the JWT
const keyRetrievalErrorCodes = [
	"ERR_JWKS_TIMEOUT",
	"ERR_JWKS_INVALID",
	"ERR_JOSE_GENERIC",
];

// Three timeouts and both delays stay below the 240 seconds after which Container Apps ends the request from Apple
const deletionRequestTimeout = 60_000;
const deletionRetryDelays = [5_000, 15_000];

// The message is logged, so it must never contain a claim value
class InvalidNotificationError extends Error {}

export async function processAppleNotification(
	token: string,
): Promise<200 | 400 | 503> {
	try {
		const { aud, events } = await verifyNotification(token);
		const event = readEvent(events);
		console.log(`Apple sent the notification ${event.type} for ${aud}.`);
		const eventTime = readEventTime(event.event_time);
		switch (event.type) {
			case "consent-revoked":
				if (eventTime === undefined) {
					throw new InvalidNotificationError("event_time is unreadable");
				}
				await endSessions(readAccountId(event.sub), eventTime);
				return 200;
			case "account-deleted":
			// The name in older versions of Apple's documentation
			case "account-delete":
				return (await deleteAccount(readAccountId(event.sub), eventTime))
					? 200
					: 503;
			default:
				return 200;
		}
	} catch (error) {
		if (error instanceof InvalidNotificationError) {
			console.warn(`Rejected a notification from Apple: ${error.message}`);
			return 400;
		}
		throw error;
	}
}

async function verifyNotification(token: string): Promise<JWTPayload> {
	try {
		return (await jwtVerify(token, appleKeys, verificationOptions)).payload;
	} catch (error) {
		if (
			!(error instanceof errors.JOSEError) ||
			keyRetrievalErrorCodes.includes(error.code)
		) {
			throw error;
		}
		// Without the error as cause, it can carry the claims
		throw new InvalidNotificationError(
			error instanceof errors.JWTClaimValidationFailed
				? `${error.code} (${error.claim})`
				: error.code,
		);
	}
}

function readEvent(events: unknown): {
	type: string;
	sub?: unknown;
	event_time?: unknown;
} {
	// Apple documents an object, but JSON text has been reported too
	const event = typeof events === "string" ? parseJson(events) : events;
	if (
		typeof event !== "object" ||
		event === null ||
		!("type" in event) ||
		typeof event.type !== "string"
	) {
		throw new InvalidNotificationError("events is unreadable");
	}
	return { ...event, type: event.type };
}

function parseJson(text: string): unknown {
	try {
		return JSON.parse(text);
	} catch {
		return undefined;
	}
}

function readAccountId(sub: unknown): string {
	if (typeof sub !== "string" || sub === "") {
		throw new InvalidNotificationError("sub is unreadable");
	}
	return sub;
}

function readEventTime(eventTime: unknown): number | undefined {
	if (typeof eventTime !== "number") {
		return undefined;
	}
	// Apple's example has seconds, but milliseconds have been reported too
	return eventTime < 100_000_000_000 ? eventTime * 1000 : eventTime;
}

async function endSessions(
	accountId: string,
	revokedAt: number,
): Promise<void> {
	const account = await findAccount(accountId);
	if (account === null) {
		return;
	}
	const { internalAdapter } = await auth.$context;
	// A late notification must not end a session from a newer sign-in
	const tokens = (
		await internalAdapter.listSessions(account.userId, {
			onlyActiveSessions: true,
		})
	)
		.filter(({ createdAt }) => createdAt.getTime() <= revokedAt)
		.map(({ token }) => token);
	if (tokens.length > 0) {
		await internalAdapter.deleteSessions(tokens);
	}
}

// Apple documents no redelivery, so a failed deletion is only repeated here
async function deleteAccount(
	accountId: string,
	deletedAt: number | undefined,
): Promise<boolean> {
	const account = await findAccount(accountId);
	if (account === null) {
		return true;
	}
	// The person can withdraw the deletion at Apple and create a new account before a late or repeated notification arrives
	if (deletedAt !== undefined && account.createdAt.getTime() > deletedAt) {
		return true;
	}
	for (const delay of deletionRetryDelays) {
		if (await requestDeletion(account.userId)) {
			return true;
		}
		await setTimeout(delay);
	}
	return requestDeletion(account.userId);
}

async function findAccount(accountId: string) {
	const { internalAdapter } = await auth.$context;
	return internalAdapter.findAccountByKey({ providerId: "apple", accountId });
}

async function requestDeletion(userId: string): Promise<boolean> {
	try {
		const issuedAt = Math.floor(Date.now() / 1000);
		const { token } = await auth.api.signJWT({
			body: {
				payload: { sub: userId, iat: issuedAt, exp: issuedAt + 60 },
			},
		});
		const response = await fetch(accountURL, {
			method: "DELETE",
			headers: { authorization: `Bearer ${token}` },
			signal: AbortSignal.timeout(deletionRequestTimeout),
		});
		if (!response.ok) {
			console.warn(
				`Deleting an account for Apple failed with status ${response.status}.`,
			);
		}
		return response.ok;
	} catch (error) {
		console.warn(
			`Deleting an account for Apple failed with ${error instanceof Error ? error.name : "an unknown error"}.`,
		);
		return false;
	}
}
