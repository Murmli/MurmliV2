import assert from "node:assert/strict";
import { test } from "node:test";
import {
	type DeviceDescription,
	type Environment,
	environmentFingerprint,
	treeChangeReason,
} from "../src/manifest.ts";

const environment: Environment = {
	flutter: "3.50.2",
	dart: "3.14.2",
	widgetbook: "3.25.0",
	playwright: "1.66.0",
	chromium: "150.0.0.0",
	node: "v26.0.0",
	os: "win32 10.0.26300",
};

const devices: DeviceDescription[] = [
	{ label: "iPhone 13", width: 390, height: 844, deviceScaleFactor: 2 },
];

test("environmentFingerprint returns the same value for equal environments and devices", () => {
	assert.equal(
		environmentFingerprint({ ...environment }, structuredClone(devices)),
		environmentFingerprint(environment, devices),
	);
});

test("environmentFingerprint differs when the Chromium version differs", () => {
	assert.notEqual(
		environmentFingerprint({ ...environment, chromium: "151.0.0.0" }, devices),
		environmentFingerprint(environment, devices),
	);
});

test("environmentFingerprint differs when a device scale factor differs", () => {
	assert.notEqual(
		environmentFingerprint(environment, [
			{ ...devices[0], deviceScaleFactor: 3 },
		]),
		environmentFingerprint(environment, devices),
	);
});

test("treeChangeReason returns undefined for equal status texts", () => {
	assert.equal(treeChangeReason(" M a.dart\n", " M a.dart\n"), undefined);
});

test("treeChangeReason names both status texts for different ones", () => {
	const reason = treeChangeReason(" M a.dart\n", " M a.dart\n?? b.dart\n");

	assert.ok(reason !== undefined);
	assert.ok(reason.includes("the run changed the tracked tree"));
	assert.ok(reason.includes("?? b.dart"));
	assert.ok(reason.includes(" M a.dart"));
});
