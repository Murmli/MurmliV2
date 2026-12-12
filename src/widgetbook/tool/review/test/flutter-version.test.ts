import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { parseFlutterVersion } from "../src/flutter-version.ts";

const machineOutput =
	'{\n  "frameworkVersion": "3.50.2",\n  "dartSdkVersion": "3.14.2"\n}\n';

describe("parseFlutterVersion", () => {
	test("plain machine output yields the framework and Dart versions", () => {
		assert.deepEqual(parseFlutterVersion(machineOutput), {
			frameworkVersion: "3.50.2",
			dartSdkVersion: "3.14.2",
		});
	});

	test("a status line before the JSON, such as the startup lock message, is skipped", () => {
		const output = `Waiting for another flutter command to release the startup lock...\r\n${machineOutput}`;

		assert.equal(parseFlutterVersion(output).frameworkVersion, "3.50.2");
	});

	test("output without a JSON object is rejected with a clear error", () => {
		assert.throws(
			() => parseFlutterVersion("Waiting for another flutter command\n"),
			/printed no JSON object/,
		);
	});
});
