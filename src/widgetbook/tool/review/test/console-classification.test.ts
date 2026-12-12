import assert from "node:assert/strict";
import { describe, test } from "node:test";
import {
	classifyMessage,
	extractSource,
	normalizeSummary,
} from "../src/console-classification.ts";
import { readConsoleFixture } from "./console-fixtures.ts";

describe("classifyMessage", () => {
	test("a later overflow line is an overflow error", () => {
		assert.equal(
			classifyMessage(
				"error",
				"Another exception was thrown: A RenderFlex overflowed by 200 pixels on the right.",
			),
			"overflow",
		);
	});

	test("the full report of the first overflow is an overflow error", () => {
		assert.equal(
			classifyMessage("error", readConsoleFixture("overflow-full-report.txt")),
			"overflow",
		);
	});

	test("a later build exception line is an exception error", () => {
		assert.equal(
			classifyMessage("error", readConsoleFixture("exception-summary.txt")),
			"exception",
		);
	});

	test("the GL driver warning is ignored", () => {
		assert.equal(
			classifyMessage(
				"warning",
				"GL Driver Message (OpenGL, Performance, GL_CLOSE_PATH_NV, High): GPU stall due to ReadPixels",
			),
			undefined,
		);
	});

	test("the script injection debug line is ignored", () => {
		assert.equal(
			classifyMessage("debug", "Injecting <script> tag. Using callback."),
			undefined,
		);
	});
});

describe("normalizeSummary", () => {
	test("the full overflow report and the later summary line give the same text", () => {
		const expected = "A RenderFlex overflowed by # pixels on the right.";

		assert.equal(
			normalizeSummary(readConsoleFixture("overflow-full-report.txt")),
			expected,
		);
		assert.equal(
			normalizeSummary(
				"Another exception was thrown: A RenderFlex overflowed by 200 pixels on the right.",
			),
			expected,
		);
	});

	test("a decimal overflow amount is replaced by one placeholder", () => {
		assert.equal(
			normalizeSummary(
				"Another exception was thrown: A RenderFlex overflowed by 12.5 pixels on the bottom.",
			),
			"A RenderFlex overflowed by # pixels on the bottom.",
		);
	});

	test("a page error text is kept", () => {
		assert.equal(
			normalizeSummary(readConsoleFixture("async-page-error.txt")),
			"Error",
		);
	});
});

describe("extractSource", () => {
	test("the full report of the web canary names no creation location", () => {
		assert.equal(
			extractSource(readConsoleFixture("overflow-full-report.txt")),
			undefined,
		);
	});

	test("the first file location after the relevant widget marker is returned", () => {
		const report = [
			"The following assertion was thrown during layout:",
			"A RenderFlex overflowed by 12 pixels on the right.",
			"",
			"The relevant error-causing widget was:",
			"  Row Row:file:///repo/src/app/lib/row.dart:42:9",
			"  Other Other:file:///repo/src/app/lib/other.dart:7:3",
		].join("\n");

		assert.equal(
			extractSource(report),
			"file:///repo/src/app/lib/row.dart:42:9",
		);
	});

	test("a package location is returned", () => {
		assert.equal(
			extractSource(
				"The relevant error-causing widget was:\n  Row Row:package:murmli/row.dart:3:1",
			),
			"package:murmli/row.dart:3:1",
		);
	});
});
