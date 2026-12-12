import assert from "node:assert/strict";
import { test } from "node:test";
import { noneViewport, phoneDevices } from "../src/devices.ts";
import {
	expectedProbeState,
	parseProbeText,
	probeMismatches,
} from "../src/probe-state.ts";

const [iPhone13, samsungGalaxyS20] = phoneDevices;

test("parseProbeText reads the five probe lines of a Samsung Galaxy S20 in Dark and en", () => {
	const state = parseProbeText([
		"size=360x800dpr=4brightness=darklocale=endisableAnimations=true",
		"size=360x800",
		"dpr=4",
		"brightness=dark",
		"locale=en",
		"disableAnimations=true",
		"",
	]);

	assert.deepEqual(state, {
		width: 360,
		height: 800,
		devicePixelRatio: 4,
		brightness: "dark",
		locale: "en",
		disableAnimations: true,
	});
});

test("parseProbeText reads a size printed with fractions", () => {
	const state = parseProbeText([
		"size=390.0x844.0",
		"dpr=3.0",
		"brightness=light",
		"locale=de",
		"disableAnimations=false",
	]);

	assert.equal(state.width, 390);
	assert.equal(state.height, 844);
	assert.equal(state.devicePixelRatio, 3);
	assert.equal(state.disableAnimations, false);
});

test("parseProbeText throws when the dpr line is missing", () => {
	assert.throws(
		() =>
			parseProbeText([
				"size=360x800",
				"brightness=dark",
				"locale=en",
				"disableAnimations=true",
			]),
		/no dpr line/,
	);
});

test("expectedProbeState takes the addon pixel ratio and not the screenshot scale", () => {
	assert.deepEqual(expectedProbeState(samsungGalaxyS20, "Dark", "en"), {
		width: 360,
		height: 800,
		devicePixelRatio: 4,
		brightness: "dark",
		locale: "en",
		disableAnimations: true,
	});
	assert.equal(
		expectedProbeState(noneViewport, "Light", "de").devicePixelRatio,
		1,
	);
});

test("probeMismatches names only brightness and locale for a light German state against iPhone 13 Dark en", () => {
	const mismatches = probeMismatches(
		expectedProbeState(iPhone13, "Dark", "en"),
		{
			width: 390,
			height: 844,
			devicePixelRatio: 3,
			brightness: "light",
			locale: "de",
			disableAnimations: true,
		},
	);

	assert.equal(mismatches.length, 2);
	assert.match(mismatches[0], /^brightness /);
	assert.match(mismatches[1], /^locale /);
});
