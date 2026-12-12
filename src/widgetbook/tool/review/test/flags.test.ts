import assert from "node:assert/strict";
import { test } from "node:test";
import { PNG } from "pngjs";
import { phoneDevices } from "../src/devices.ts";
import {
	captureFlags,
	countFlags,
	type HashedCapture,
	pairFlags,
} from "../src/flags.ts";

type Rectangle = {
	left: number;
	top: number;
	width: number;
	height: number;
};

function makePng(
	size: number,
	darkRectangles: Rectangle[],
	background = 255,
): Buffer {
	const png = new PNG({ width: size, height: size });
	png.data.fill(background);
	for (const { left, top, width, height } of darkRectangles) {
		for (let row = top; row < top + height; row += 1) {
			for (let column = left; column < left + width; column += 1) {
				const offset = (row * size + column) * 4;
				png.data.fill(0, offset, offset + 3);
			}
		}
	}
	return PNG.sync.write(png);
}

function flagsOf(png: Buffer, deviceScaleFactor = 1) {
	const target = {
		path: "components/a/b",
		device: { ...phoneDevices[0], deviceScaleFactor },
		theme: "Light",
		language: "de",
	};
	return captureFlags(target, "capture.png", png);
}

function kinds(png: Buffer, deviceScaleFactor = 1): string[] {
	return flagsOf(png, deviceScaleFactor).map(({ kind }) => kind);
}

test("captureFlags flags a single colour image as monochrome and not as empty", () => {
	assert.deepEqual(kinds(makePng(100, [])), ["monochrome"]);
});

test("captureFlags flags an image with 99.96 percent background as empty and not as monochrome", () => {
	const flags = flagsOf(
		makePng(100, [{ left: 49, top: 49, width: 2, height: 2 }]),
		1,
	);

	assert.deepEqual(
		flags.map(({ kind }) => kind),
		["empty"],
	);
	assert.equal(flags[0].detail, "share 99.96 %");
});

test("captureFlags gives no flag for an image with 99 percent background", () => {
	assert.deepEqual(
		kinds(makePng(100, [{ left: 45, top: 45, width: 10, height: 10 }])),
		[],
	);
});

test("captureFlags flags content within the right edge band of only some rows as edge naming the rows", () => {
	const flags = flagsOf(
		makePng(100, [{ left: 98, top: 10, width: 2, height: 10 }]),
		2,
	);

	assert.deepEqual(
		flags.map(({ kind }) => kind),
		["edge"],
	);
	assert.equal(flags[0].detail, "10 rows on the right");
});

test("captureFlags names the left side for content in the left edge band", () => {
	const flags = flagsOf(
		makePng(100, [{ left: 0, top: 30, width: 2, height: 1 }]),
		2,
	);

	assert.equal(
		flags.find(({ kind }) => kind === "edge")?.detail,
		"1 row on the left",
	);
});

test("captureFlags gives no edge flag when both outer bands hold content in the same rows", () => {
	assert.deepEqual(
		kinds(
			makePng(100, [
				{ left: 0, top: 10, width: 2, height: 10 },
				{ left: 98, top: 10, width: 2, height: 10 },
			]),
			2,
		),
		[],
	);
});

test("captureFlags ignores content just inside the edge band", () => {
	assert.deepEqual(
		kinds(makePng(100, [{ left: 96, top: 10, width: 2, height: 10 }]), 2),
		[],
	);
});

function capture(
	theme: string,
	language: string,
	sha256: string,
	path = "components/a/b",
): HashedCapture {
	const device = phoneDevices[0];
	return {
		target: { path, device, theme, language },
		file: `${path}--${theme}-${language}.png`,
		sha256,
	};
}

test("pairFlags flags equal hashes for Light and Dark at the same use case, device and language as identical-theme", () => {
	const flags = pairFlags([
		capture("Dark", "de", "same"),
		capture("Light", "de", "same"),
		capture("Light", "en", "light"),
		capture("Dark", "en", "dark"),
	]);

	assert.deepEqual(flags, [
		{
			kind: "identical-theme",
			useCase: "components/a/b",
			device: "iPhone 13",
			language: "de",
			files: ["components/a/b--Light-de.png", "components/a/b--Dark-de.png"],
			detail: "identical across themes",
		},
	]);
});

test("pairFlags flags equal hashes for de and en at the same theme as identical-language", () => {
	const flags = pairFlags([
		capture("Light", "en", "same"),
		capture("Light", "de", "same"),
		capture("Dark", "de", "german"),
		capture("Dark", "en", "english"),
	]);

	assert.deepEqual(flags, [
		{
			kind: "identical-language",
			useCase: "components/a/b",
			device: "iPhone 13",
			theme: "Light",
			files: ["components/a/b--Light-de.png", "components/a/b--Light-en.png"],
			detail: "identical across languages",
		},
	]);
});

test("pairFlags gives no flag when all four hashes differ", () => {
	assert.deepEqual(
		pairFlags([
			capture("Light", "de", "one"),
			capture("Light", "en", "two"),
			capture("Dark", "de", "three"),
			capture("Dark", "en", "four"),
		]),
		[],
	);
});

test("pairFlags does not pair captures of different use cases", () => {
	assert.deepEqual(
		pairFlags([
			capture("Light", "de", "same", "components/a/b"),
			capture("Dark", "de", "same", "components/a/c"),
		]),
		[],
	);
});

test("countFlags counts every kind including kinds without flags", () => {
	const counts = countFlags(
		pairFlags([capture("Light", "de", "same"), capture("Dark", "de", "same")]),
	);

	assert.deepEqual(counts, {
		empty: 0,
		monochrome: 0,
		edge: 0,
		"identical-theme": 1,
		"identical-language": 0,
	});
});
