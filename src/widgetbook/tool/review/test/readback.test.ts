import assert from "node:assert/strict";
import { test } from "node:test";
import { PNG } from "pngjs";
import {
	type CaptureCheckInput,
	captureProblemsReason,
	checkCapture,
	hashImage,
} from "../src/capture.ts";
import { noneViewport, phoneDevices } from "../src/devices.ts";
import {
	expectedProbeState,
	parseProbeText,
	probeMismatches,
	readbackReasons,
} from "../src/readback.ts";
import { routeFor } from "../src/route.ts";

const [iPhone13, samsungGalaxyS20] = phoneDevices;

function image(width: number, height: number, shade = 255): Buffer {
	const png = new PNG({ width, height });
	png.data.fill(shade);
	return PNG.sync.write(png);
}

function captureInput(
	overrides: Partial<CaptureCheckInput> = {},
): CaptureCheckInput {
	const target = {
		path: "components/lists/listentry/menu-states",
		device: iPhone13,
		theme: "Dark",
		language: "en",
	};
	return {
		target,
		hash: routeFor(target),
		documentLanguage: "en",
		image: image(780, 1688),
		welcomeHashes: new Set(),
		...overrides,
	};
}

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

test("readbackReasons lists the failed combinations and skips successful ones", () => {
	const reasons = readbackReasons([
		{
			device: "iPhone 13",
			theme: "Dark",
			language: "en",
			ok: true,
			mismatches: [],
		},
		{
			device: "iPhone SE",
			theme: "Light",
			language: "de",
			ok: false,
			mismatches: ["width expected 375, got 390"],
		},
	]);

	assert.deepEqual(reasons, [
		"state read-back failed: iPhone SE/Light/de: width expected 375, got 390",
	]);
});

test("checkCapture reports no problem for a capture that matches its target", () => {
	assert.deepEqual(checkCapture(captureInput()), []);
});

test("checkCapture accepts a reordered query of the address", () => {
	const target = captureInput().target;
	const query = new URLSearchParams(routeFor(target).slice(3));
	const reordered = new URLSearchParams([...query].reverse());

	assert.deepEqual(
		checkCapture(captureInput({ hash: `#/?${reordered.toString()}` })),
		[],
	);
});

test("checkCapture reports an image whose size is not window times scale factor", () => {
	const problems = checkCapture(captureInput({ image: image(390, 844) }));

	assert.deepEqual(problems, ["image is 390x844 pixels, expected 780x1688"]);
});

test("checkCapture reports a document language other than the language", () => {
	const problems = checkCapture(captureInput({ documentLanguage: "de" }));

	assert.deepEqual(problems, ['document language is "de", expected "en"']);
});

test("checkCapture reports an address that names another theme", () => {
	const input = captureInput();
	const problems = checkCapture({
		...input,
		hash: routeFor({ ...input.target, theme: "Light" }),
	});

	assert.equal(problems.length, 1);
	assert.match(problems[0], /^address theme is /);
});

test("checkCapture reports an image that is a welcome page of the device", () => {
	const welcome = image(780, 1688, 10);
	const problems = checkCapture(
		captureInput({
			image: welcome,
			welcomeHashes: new Set([hashImage(welcome)]),
		}),
	);

	assert.deepEqual(problems, ["the image is the Widgetbook welcome page"]);
});

test("captureProblemsReason lists at most 20 files and counts the rest", () => {
	const problems = Array.from({ length: 22 }, (_, index) => ({
		file: `capture-${index}.png`,
		problems: ["the image is the Widgetbook welcome page"],
	}));

	const reason = captureProblemsReason(problems);

	assert.ok(reason !== undefined);
	assert.ok(reason.startsWith("captures failed the state check: 22\n"));
	assert.ok(reason.includes("capture-19.png: "));
	assert.ok(!reason.includes("capture-20.png"));
	assert.ok(reason.endsWith("and 2 more"));
	assert.equal(captureProblemsReason([]), undefined);
});
