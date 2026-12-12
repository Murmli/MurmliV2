import assert from "node:assert/strict";
import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, before, describe, it } from "node:test";
import { startServer } from "../src/server.ts";

describe("startServer", () => {
	let workDirectory: string;
	let server: Awaited<ReturnType<typeof startServer>>;

	before(async () => {
		workDirectory = await mkdtemp(join(tmpdir(), "review-server-"));
		const root = join(workDirectory, "root");
		await mkdir(root);
		await writeFile(join(root, "index.html"), "<p>home</p>");
		await writeFile(
			join(root, "module.wasm"),
			new Uint8Array([0, 97, 115, 109]),
		);
		await writeFile(join(workDirectory, "secret.txt"), "outside the root");
		server = await startServer(root);
	});

	after(async () => {
		await server.close();
		await rm(workDirectory, { recursive: true, force: true });
	});

	it("startServer_AnyRoot_ListensOnLoopbackOnly", () => {
		assert.match(server.url, /^http:\/\/127\.0\.0\.1:\d+$/);
	});

	it("GET_RootPath_ServesIndexHtmlWithoutCache", async () => {
		const response = await fetch(`${server.url}/`);

		assert.equal(response.status, 200);
		assert.equal(response.headers.get("cache-control"), "no-store");
		assert.equal(
			response.headers.get("content-type"),
			"text/html; charset=utf-8",
		);
		assert.equal(await response.text(), "<p>home</p>");
	});

	it("GET_WasmFile_ServesApplicationWasm", async () => {
		const response = await fetch(`${server.url}/module.wasm`);

		assert.equal(response.status, 200);
		assert.equal(response.headers.get("content-type"), "application/wasm");
		assert.equal(response.headers.get("cache-control"), "no-store");
	});

	it("GET_MissingFile_Answers404WithoutCache", async () => {
		const response = await fetch(`${server.url}/missing.js`);

		assert.equal(response.status, 404);
		assert.equal(response.headers.get("cache-control"), "no-store");
	});

	it("GET_EscapedTraversalOutsideRoot_Answers403AndLeaksNothing", async () => {
		const response = await fetch(`${server.url}/..%2fsecret.txt`);

		assert.equal(response.status, 403);
		assert.equal(await response.text(), "");
	});

	it("GET_MalformedEscape_Answers400", async () => {
		const response = await fetch(`${server.url}/%E0%A4%A`);

		assert.equal(response.status, 400);
	});

	it("POST_AnyPath_Answers405", async () => {
		const response = await fetch(`${server.url}/`, { method: "POST" });

		assert.equal(response.status, 405);
		assert.equal(response.headers.get("allow"), "GET, HEAD");
	});
});
