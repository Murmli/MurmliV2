import assert from "node:assert/strict";
import { test } from "node:test";
import { PNG } from "pngjs";
import { checkCapture, hashImage } from "../src/capture-check.ts";
import { phoneDevices } from "../src/devices.ts";
import { routeFor } from "../src/route.ts";

const [iPhone13] = phoneDevices;

type CaptureCheckInput = Parameters<typeof checkCapture>[0];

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
