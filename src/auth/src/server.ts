import { createHash, timingSafeEqual } from "node:crypto";
import {
	createServer,
	type IncomingMessage,
	type ServerResponse,
} from "node:http";
import type { TLSSocket } from "node:tls";
import { getMigrations } from "better-auth/db/migration";
import { getRequest, setResponse } from "better-call/node";
import { handleAdminRequest } from "./authentication/admin.ts";
import { processAppleNotification } from "./authentication/apple-notifications.ts";
import { adminOrigin, auth, baseURL } from "./authentication/auth.ts";
import {
	createCredentialUser,
	deleteUser,
	userExists,
} from "./authentication/users.ts";
import { pool } from "./infrastructure/database.ts";
import { requireEnvironment } from "./infrastructure/environment.ts";

const maximumRequestBodyLength = 4096;
const maximumAuthRequestBodyLength = 64 * 1024;

const serviceAuthorizationDigest = digest(
	`Bearer ${requireEnvironment("AUTH_SERVICE_KEY")}`,
);

const discoveryDocument = JSON.stringify({
	issuer: baseURL,
	jwks_uri: `${baseURL}/api/auth/jwks`,
});

export async function run(
	shutdownTelemetry: () => Promise<void>,
): Promise<void> {
	try {
		const { runMigrations } = await getMigrations(auth.options);
		await runMigrations();
		await seedUser();
	} catch (error) {
		console.error(error);
		await terminate(shutdownTelemetry, 1);
	}

	const server = createServer(async (request, response) => {
		try {
			const { origin } = request.headers;
			if (origin !== undefined && origin !== adminOrigin) {
				response.writeHead(403);
				response.end();
				return;
			}
			if (origin === undefined) {
				// A browser sends the cookie of the admin area on navigations too, the app never sends one
				delete request.headers.cookie;
			}
			if (
				Number(request.headers["content-length"]) > maximumAuthRequestBodyLength
			) {
				response.writeHead(413);
				response.end();
				return;
			}
			const { pathname } = new URL(request.url ?? "/", "http://localhost");
			if (request.method === "GET" && pathname === "/health") {
				response.writeHead(200, { "content-type": "text/plain" });
				response.end("Healthy");
			} else if (
				request.method === "GET" &&
				pathname === "/.well-known/openid-configuration"
			) {
				response.writeHead(200, { "content-type": "application/json" });
				response.end(discoveryDocument);
			} else if (
				request.method === "POST" &&
				pathname === "/service/delete-user"
			) {
				await handleDeleteUser(request, response);
			} else if (
				request.method === "POST" &&
				pathname === "/apple/notifications"
			) {
				await handleAppleNotification(request, response);
			} else {
				await handleAuthRequest(
					request,
					response,
					origin === undefined ? auth.handler : handleAdminRequest,
				);
			}
		} catch (error) {
			console.error(error);
			if (!response.headersSent) {
				response.writeHead(500);
			}
			response.end();
		}
	});
	server.listen(Number(requireEnvironment("PORT")));

	let shuttingDown = false;
	const shutdown = async () => {
		if (shuttingDown) {
			return;
		}
		shuttingDown = true;
		// Container Apps kills the replica 30 seconds after SIGTERM
		setTimeout(() => server.closeAllConnections(), 10_000).unref();
		await new Promise<void>((resolve) => server.close(() => resolve()));
		await terminate(shutdownTelemetry, 0);
	};
	process.on("SIGTERM", shutdown);
	process.on("SIGINT", shutdown);
}

async function terminate(
	shutdownTelemetry: () => Promise<void>,
	exitCode: number,
): Promise<never> {
	try {
		await shutdownTelemetry();
	} catch (error) {
		console.error("Shutting down the telemetry failed.", error);
	}
	await pool.end();
	process.exit(exitCode);
}

async function seedUser(): Promise<void> {
	const email = process.env.SEED_USER_EMAIL;
	const password = process.env.SEED_USER_PASSWORD;
	if (email && password && !(await userExists(email))) {
		await createCredentialUser(
			email,
			"Test",
			password,
			process.env.SEED_USER_ID,
		);
	}
}

// Mirrors toNodeHandler of better-call, which does not limit the body size
async function handleAuthRequest(
	request: IncomingMessage,
	response: ServerResponse,
	handler: (request: Request) => Promise<Response>,
): Promise<void> {
	const protocol =
		request.headers["x-forwarded-proto"] ||
		((request.socket as TLSSocket).encrypted ? "https" : "http");
	const base = `${protocol}://${request.headers[":authority"] || request.headers.host}`;
	await setResponse(
		response,
		await handler(
			getRequest({
				base,
				request,
				bodySizeLimit: maximumAuthRequestBodyLength,
			}),
		),
	);
}

async function handleDeleteUser(
	request: IncomingMessage,
	response: ServerResponse,
): Promise<void> {
	if (
		!timingSafeEqual(
			digest(request.headers.authorization ?? ""),
			serviceAuthorizationDigest,
		)
	) {
		response.writeHead(401);
		response.end();
		return;
	}

	const userId = await readBodyProperty(request, "userId");
	if (userId === undefined) {
		response.writeHead(400);
		response.end();
		return;
	}

	const { appleRevocationFailed } = await deleteUser(userId);
	if (appleRevocationFailed) {
		response.writeHead(200, { "content-type": "application/json" });
		response.end(JSON.stringify({ appleRevocationFailed }));
	} else {
		response.writeHead(204);
		response.end();
	}
}

async function handleAppleNotification(
	request: IncomingMessage,
	response: ServerResponse,
): Promise<void> {
	const token = await readBodyProperty(request, "payload");
	response.writeHead(
		token === undefined ? 400 : await processAppleNotification(token),
	);
	response.end();
}

function digest(value: string): Buffer {
	return createHash("sha256").update(value).digest();
}

async function readBodyProperty(
	request: IncomingMessage,
	name: string,
): Promise<string | undefined> {
	let body = "";
	for await (const chunk of request.setEncoding("utf8")) {
		body += chunk;
		if (body.length > maximumRequestBodyLength) {
			return undefined;
		}
	}
	try {
		const value = JSON.parse(body)?.[name];
		return typeof value === "string" && value !== "" ? value : undefined;
	} catch {
		return undefined;
	}
}
