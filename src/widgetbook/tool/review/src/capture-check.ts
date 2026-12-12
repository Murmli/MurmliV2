import { createHash } from "node:crypto";
import { type CaptureTarget, groupValue } from "./route.ts";

const pngWidthOffset = 16;
const pngHeightOffset = 20;

type CaptureCheckInput = {
	target: CaptureTarget;
	hash: string;
	documentLanguage: string;
	image: Buffer;
	welcomeHashes: ReadonlySet<string>;
};

export function checkCapture(input: CaptureCheckInput): string[] {
	const { target, hash, documentLanguage, image, welcomeHashes } = input;
	const problems = queryProblems(target, hash);
	if (documentLanguage !== target.language) {
		problems.push(
			`document language is "${documentLanguage}", expected "${target.language}"`,
		);
	}
	const expectedWidth = target.device.width * target.device.deviceScaleFactor;
	const expectedHeight = target.device.height * target.device.deviceScaleFactor;
	const width = image.readUInt32BE(pngWidthOffset);
	const height = image.readUInt32BE(pngHeightOffset);
	if (width !== expectedWidth || height !== expectedHeight) {
		problems.push(
			`image is ${width}x${height} pixels, expected ${expectedWidth}x${expectedHeight}`,
		);
	}
	if (welcomeHashes.has(hashImage(image))) {
		problems.push("the image is the Widgetbook welcome page");
	}
	return problems;
}

export function hashImage(image: Buffer): string {
	return createHash("sha256").update(image).digest("hex");
}

function queryProblems(target: CaptureTarget, hash: string): string[] {
	const query = new URLSearchParams(hash.slice(hash.indexOf("?") + 1));
	const expectations: [string, string][] = [
		["path", target.path],
		["viewport", groupValue(target.device.label)],
		["theme", groupValue(target.theme)],
		["language", groupValue(target.language)],
	];
	return expectations.flatMap(([name, expected]) => {
		const actual = query.get(name);
		return actual === expected
			? []
			: [`address ${name} is "${actual}", expected "${expected}"`];
	});
}
