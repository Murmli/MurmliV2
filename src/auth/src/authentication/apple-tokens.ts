import type { AuthContext } from "@better-auth/core";
import { decryptOAuthToken, setTokenUtil } from "better-auth/oauth2";
import { decodeJwt, importPKCS8, SignJWT } from "jose";
import { requireEnvironment } from "../infrastructure/environment.ts";

const appleOrigin = "https://appleid.apple.com";
const bundleIdentifier = requireEnvironment("APPLE_BUNDLE_IDENTIFIER");
const teamId = requireEnvironment("APPLE_TEAM_ID");
const keyId = requireEnvironment("SIGN_IN_WITH_APPLE_KEY_ID");
const key = await importKey(requireEnvironment("SIGN_IN_WITH_APPLE_KEY"));

// The API gives up on a deletion after 10 seconds
const timeout = 5_000;

// The message is logged, so it must never contain a token, a code or the id of an Apple Account
class AppleTokenError extends Error {}

export async function storeAppleRefreshToken(
	authorizationCode: string,
	userId: string,
	context: AuthContext,
): Promise<void> {
	try {
		const { id_token, refresh_token } = JSON.parse(
			await post(
				"/auth/token",
				{ grant_type: "authorization_code", code: authorizationCode },
				AbortSignal.timeout(timeout),
			),
		);
		if (typeof refresh_token !== "string") {
			throw new AppleTokenError("a response without a refresh token");
		}
		const { sub } = decodeJwt(id_token);
		const account = (await context.internalAdapter.findAccounts(userId)).find(
			({ providerId, accountId }) =>
				providerId === "apple" && accountId === sub,
		);
		if (!account) {
			throw new AppleTokenError("a code of another Apple Account");
		}
		// updateAccount never encrypts
		await context.internalAdapter.updateAccount(account.id, {
			refreshToken: await setTokenUtil(refresh_token, context),
		});
	} catch (error) {
		console.warn(
			`Storing a refresh token from Apple failed with ${describeError(error)}.`,
		);
	}
}

export async function revokeAppleRefreshToken(
	encryptedToken: string | null | undefined,
	context: Pick<AuthContext, "options" | "secretConfig">,
): Promise<boolean> {
	try {
		if (!encryptedToken) {
			throw new AppleTokenError("no stored token");
		}
		// It only reads these two properties, and auth.$context does not fit the whole type
		const token = await decryptOAuthToken(
			encryptedToken,
			context as AuthContext,
		);
		const signal = AbortSignal.timeout(timeout);
		// Apple also confirms the revocation of a token that is long invalid, only this request shows that it is still valid
		await post(
			"/auth/token",
			{ grant_type: "refresh_token", refresh_token: token },
			signal,
		);
		await post(
			"/auth/revoke",
			{ token, token_type_hint: "refresh_token" },
			signal,
		);
		return true;
	} catch (error) {
		console.warn(
			`Revoking a refresh token from Apple failed with ${describeError(error)}.`,
		);
		return false;
	}
}

async function importKey(value: string) {
	if (value === "none") {
		return undefined;
	}
	try {
		return await importPKCS8(Buffer.from(value, "base64").toString(), "ES256");
	} catch {
		throw new Error(
			'The environment variable SIGN_IN_WITH_APPLE_KEY is unreadable. Expected is the whole .p8 file from Apple, encoded as Base64, or "none".',
		);
	}
}

async function post(
	path: string,
	parameters: Record<string, string>,
	signal: AbortSignal,
): Promise<string> {
	const response = await fetch(new URL(path, appleOrigin), {
		method: "POST",
		body: new URLSearchParams({
			client_id: bundleIdentifier,
			client_secret: await createClientSecret(),
			...parameters,
		}),
		signal,
	});
	const body = await response.text();
	if (!response.ok) {
		throw new AppleTokenError(
			`status ${response.status} from ${path} (${readErrorCode(body)})`,
		);
	}
	return body;
}

// Better Auth's Apple provider must never get this secret, it would open its redirect flow
async function createClientSecret(): Promise<string> {
	if (key === undefined || keyId === "none") {
		throw new AppleTokenError("no key");
	}
	return new SignJWT()
		.setProtectedHeader({ alg: "ES256", kid: keyId })
		.setIssuer(teamId)
		.setIssuedAt()
		.setExpirationTime("5m")
		.setAudience(appleOrigin)
		.setSubject(bundleIdentifier)
		.sign(key);
}

function readErrorCode(body: string): string {
	try {
		const { error } = JSON.parse(body);
		return typeof error === "string" ? error : "no error code";
	} catch {
		return "no error code";
	}
}

function describeError(error: unknown): string {
	if (error instanceof AppleTokenError) {
		return error.message;
	}
	return error instanceof Error ? error.name : "an unknown error";
}
