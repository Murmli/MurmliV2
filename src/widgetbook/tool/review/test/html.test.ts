import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { capturePath, escapeHtml } from "../src/html.ts";

const currentRun = "2026-12-11T19-30-05Z-ab12cd3";
const otherRun = "2026-12-10T08-00-00Z-0123abc";

describe("escapeHtml", () => {
	test("a script tag with quotes and an ampersand leaves no raw markup character", () => {
		const escaped = escapeHtml(`<script>alert("x")</script> & 'y'`);

		assert.equal(
			escaped,
			"&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt; &amp; &#39;y&#39;",
		);
	});

	test("text without markup characters stays unchanged", () => {
		assert.equal(escapeHtml("Titel von Dialogen"), "Titel von Dialogen");
	});

	test("an already escaped entity is escaped again instead of passing through", () => {
		assert.equal(escapeHtml("&lt;"), "&amp;lt;");
	});
});

describe("capturePath", () => {
	const file = "a__b--iphone-13--Light-de.png";

	test("a capture of the current run is linked below captures", () => {
		assert.equal(
			capturePath(currentRun, currentRun, file),
			"captures/a__b--iphone-13--Light-de.png",
		);
	});

	test("a capture of another valid run is linked through the parent folder", () => {
		assert.equal(
			capturePath(currentRun, otherRun, file),
			`../${otherRun}/captures/a__b--iphone-13--Light-de.png`,
		);
	});

	test("parentheses in a file name are kept in the path", () => {
		assert.equal(
			capturePath(currentRun, currentRun, "a(b)--none--Dark-en.png"),
			"captures/a(b)--none--Dark-en.png",
		);
	});

	test("file names with a dot-dot, a slash or a backslash give no path", () => {
		for (const unsafe of [
			"..png",
			"a..b.png",
			"../x.png",
			"a/b.png",
			"a\\b.png",
			"x.html",
			"",
		]) {
			assert.equal(capturePath(currentRun, currentRun, unsafe), undefined);
		}
	});

	test("a run name outside the run pattern gives no path", () => {
		for (const unsafe of ["../etc", "run-1", `${otherRun}/..`, ""]) {
			assert.equal(capturePath(currentRun, unsafe, file), undefined);
		}
	});
});
