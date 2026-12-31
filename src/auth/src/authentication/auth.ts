import { betterAuth } from "better-auth";
import { createAuthMiddleware } from "better-auth/api";
import { bearer, jwt } from "better-auth/plugins";
import { PostgresDialect } from "kysely";
import { pool } from "../infrastructure/database.ts";
import { requireEnvironment } from "../infrastructure/environment.ts";
import { storeAppleRefreshToken } from "./apple-tokens.ts";
import { isInitialAdmin } from "./initial-admins.ts";

export const baseURL = requireEnvironment("BETTER_AUTH_URL");
export const adminOrigin = requireEnvironment("ADMIN_ORIGIN");

export const auth = betterAuth({
	baseURL,
	trustedOrigins: [adminOrigin],
	// __Host- keeps other hosts of the domain from planting a cookie of the same name, useSecureCookies would put __Secure- in front of it
	...(baseURL.startsWith("https://") && {
		advanced: {
			useSecureCookies: false,
			cookiePrefix: "__Host-better-auth",
			defaultCookieAttributes: { secure: true },
		},
	}),
	database: {
		dialect: new PostgresDialect({ pool }),
		type: "postgres",
		schemaName: "better-auth",
		// The object form of database disables transactions unless this is set
		transaction: true,
	},
	emailAndPassword: { enabled: true, disableSignUp: true },
	session: { expiresIn: 60 * 60 * 24 * 30 },
	socialProviders: {
		apple: {
			// Identity tokens carry the bundle id (iOS app) or the services id (admin area) as audience, the ID token flow needs no client secret
			clientId: [
				requireEnvironment("APPLE_BUNDLE_IDENTIFIER"),
				requireEnvironment("APPLE_SERVICES_ID"),
			],
			// Better Auth requires an email per user, Murmli stores none from Apple
			mapProfileToUser: (profile) => ({
				email: `${profile.sub}@apple.placeholder.invalid`,
			}),
		},
		google: {
			// Android ID tokens carry the web client id (the app's serverClientId) as audience, the ID token flow needs no client secret
			clientId: requireEnvironment("GOOGLE_WEB_CLIENT_ID"),
			// Better Auth requires an email per user, Murmli stores no email, name or picture from Google
			mapProfileToUser: (profile) => ({
				email: `${profile.sub}@google.placeholder.invalid`,
				name: "",
				image: undefined,
				emailVerified: false,
			}),
		},
	},
	account: { encryptOAuthTokens: true },
	hooks: {
		after: createAuthMiddleware(async ({ path, body, context }) => {
			// Also runs after a failed sign-in, only a successful one has a new session
			if (
				path !== "/sign-in/social" ||
				context.newSession === null ||
				body.provider !== "apple"
			) {
				return;
			}
			const authorizationCode = body.additionalData?.authorizationCode;
			if (typeof authorizationCode === "string") {
				await storeAppleRefreshToken(
					authorizationCode,
					context.newSession.user.id,
					context,
				);
			}
		}),
	},
	databaseHooks: {
		// Provider ID tokens carry personal data such as Google's email, name and picture, Murmli stores none
		account: {
			create: { before: async () => ({ data: { idToken: null } }) },
			update: { before: async () => ({ data: { idToken: null } }) },
		},
	},
	plugins: [
		bearer({ requireSignature: true }),
		jwt({
			// .NET cannot validate EdDSA (the default), and stored keys keep their algorithm
			jwks: { keyPairConfig: { alg: "ES256" } },
			jwt: {
				issuer: baseURL,
				audience: requireEnvironment("JWT_AUDIENCE"),
				// Without definePayload the token would carry email and name
				definePayload: async ({ user }) =>
					(await isInitialAdmin(user.id)) ? { initial_admin: true } : {},
			},
		}),
	],
});
