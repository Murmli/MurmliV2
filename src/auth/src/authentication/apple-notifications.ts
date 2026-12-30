import { createRemoteJWKSet, errors, jwtVerify } from "jose";
import { requireEnvironment } from "../infrastructure/environment.ts";
import { auth } from "./auth.ts";

export interface AppleNotificationResult {
	userToDelete: string | null;
}

interface AppleEvent {
	type: string;
	subject: string;
	time: Date;
}

const appleKeys = createRemoteJWKSet(
	new URL("https://appleid.apple.com/auth/keys"),
);

const audience = [
	requireEnvironment("APPLE_BUNDLE_IDENTIFIER"),
	requireEnvironment("APPLE_SERVICES_ID"),
];

// Apple does not document the unit of event_time, seconds reach this value only in the year 5138
const smallestMillisecondTimestamp = 1e11;

/** Returns undefined for a notification that is unreadable, not from Apple or for another app, and throws if Apple's keys are unavailable. */
export async function processAppleNotification(
	payload: string,
): Promise<AppleNotificationResult | undefined> {
	const event = await readEvent(payload);
	if (event === undefined) {
		return undefined;
	}

	switch (event.type) {
		case "consent-revoked": {
			const userId = await findUserId(event.subject);
			if (userId !== undefined) {
				await endSessions(userId, event.time);
			}
			return { userToDelete: null };
		}
		case "account-deleted":
		// The name in earlier versions of Apple's documentation
		case "account-delete":
			return { userToDelete: (await findUserId(event.subject)) ?? null };
		default:
			return { userToDelete: null };
	}
}

async function readEvent(payload: string): Promise<AppleEvent | undefined> {
	try {
		const { payload: claims } = await jwtVerify(payload, appleKeys, {
			issuer: "https://appleid.apple.com",
			audience,
			algorithms: ["RS256"],
		});
		return parseEvent(claims.events);
	} catch (error) {
		if (error instanceof errors.JOSEError && !isKeyRetrievalError(error)) {
			return undefined;
		}
		throw error;
	}
}

function isKeyRetrievalError({ code }: errors.JOSEError): boolean {
	return (
		// jose has no own class for a response other than 200 or without JSON
		code === errors.JOSEError.code ||
		code === errors.JWKSTimeout.code ||
		code === errors.JWKSInvalid.code
	);
}

// Apple does not document whether events is an object or its JSON text
function parseEvent(events: unknown): AppleEvent | undefined {
	let event: Record<string, unknown>;
	try {
		event = (typeof events === "string" ? JSON.parse(events) : events) ?? {};
	} catch {
		return undefined;
	}
	const { type, sub, event_time: time } = event;
	return typeof type === "string" && typeof sub === "string"
		? { type, subject: sub, time: parseEventTime(time) }
		: undefined;
}

function parseEventTime(value: unknown): Date {
	if (typeof value === "number") {
		const time = new Date(
			value > smallestMillisecondTimestamp ? value : value * 1000,
		);
		if (!Number.isNaN(time.getTime())) {
			return time;
		}
	}
	return new Date();
}

async function findUserId(subject: string): Promise<string | undefined> {
	const context = await auth.$context;
	const owner = await context.internalAdapter.findAccountOwnerByKey({
		providerId: "apple",
		accountId: subject,
	});
	return owner?.kind === "owned" ? owner.user.id : undefined;
}

// A repeated or late notification must not end a session of a later sign-in
async function endSessions(userId: string, createdUntil: Date): Promise<void> {
	const context = await auth.$context;
	await context.adapter.deleteMany({
		model: "session",
		where: [
			{ field: "userId", value: userId },
			{ field: "createdAt", operator: "lte", value: createdUntil },
		],
	});
}
