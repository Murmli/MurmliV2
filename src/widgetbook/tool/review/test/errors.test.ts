import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { classifyMessage } from "../src/errors.ts";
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
