import { once } from "node:events";
import { createReadStream } from "node:fs";
import { stat } from "node:fs/promises";
import {
	createServer,
	type IncomingMessage,
	type ServerResponse,
} from "node:http";
import type { AddressInfo } from "node:net";
import { extname, join, resolve, sep } from "node:path";
import { pipeline } from "node:stream/promises";

export type LocalServer = {
	url: string;
	close(): Promise<void>;
};

const contentTypes: Record<string, string> = {
	".html": "text/html; charset=utf-8",
	".js": "text/javascript",
	".mjs": "text/javascript",
	".json": "application/json",
	".wasm": "application/wasm",
	".css": "text/css",
	".png": "image/png",
	".svg": "image/svg+xml",
	".ttf": "font/ttf",
	".otf": "font/otf",
	".woff2": "font/woff2",
	".ico": "image/x-icon",
};

export async function startServer(rootDirectory: string): Promise<LocalServer> {
	const root = resolve(rootDirectory);
	const server = createServer((request, response) => {
		respond(root, request, response).catch(() => response.destroy());
	});
	server.listen(0, "127.0.0.1");
	await once(server, "listening");
	const { port } = server.address() as AddressInfo;
	return {
		url: `http://127.0.0.1:${port}`,
		close: async () => {
			const closed = once(server, "close");
			server.close();
			server.closeAllConnections();
			await closed;
		},
	};
}

async function respond(
	root: string,
	request: IncomingMessage,
	response: ServerResponse,
): Promise<void> {
	if (request.method !== "GET" && request.method !== "HEAD") {
		fail(response, 405, { allow: "GET, HEAD" });
		return;
	}
	let pathname: string;
	try {
		pathname = decodeURIComponent(
			new URL(request.url ?? "/", "http://127.0.0.1").pathname,
		);
	} catch {
		fail(response, 400);
		return;
	}
	const target = resolve(root, `.${pathname}`);
	if (target !== root && !target.startsWith(root + sep)) {
		fail(response, 403);
		return;
	}
	const file = await findFile(target);
	if (file === undefined) {
		fail(response, 404);
		return;
	}
	response.writeHead(200, {
		"cache-control": "no-store",
		"content-length": file.size,
		"content-type":
			contentTypes[extname(file.path).toLowerCase()] ??
			"application/octet-stream",
	});
	if (request.method === "HEAD") {
		response.end();
		return;
	}
	await pipeline(createReadStream(file.path), response);
}

async function findFile(
	target: string,
): Promise<{ path: string; size: number } | undefined> {
	try {
		const entry = await stat(target);
		if (entry.isFile()) {
			return { path: target, size: entry.size };
		}
		if (!entry.isDirectory()) {
			return undefined;
		}
		const index = join(target, "index.html");
		const indexEntry = await stat(index);
		return indexEntry.isFile()
			? { path: index, size: indexEntry.size }
			: undefined;
	} catch {
		return undefined;
	}
}

function fail(
	response: ServerResponse,
	status: number,
	headers: Record<string, string> = {},
): void {
	response.writeHead(status, { "cache-control": "no-store", ...headers });
	response.end();
}
