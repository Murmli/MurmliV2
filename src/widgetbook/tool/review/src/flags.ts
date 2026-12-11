import { PNG } from "pngjs";
import { languages, themes } from "./devices.ts";
import type { CaptureTarget } from "./route.ts";

export const flagThresholds = {
	emptyShare: 0.999,
	monochromeShare: 0.9999,
	edgeBandCssPixels: 1,
} as const;

export const flagKinds = [
	"empty",
	"monochrome",
	"edge",
	"identical-theme",
	"identical-language",
] as const;

export type FlagKind = (typeof flagKinds)[number];

export type Flag = {
	kind: FlagKind;
	useCase: string;
	device: string;
	theme?: string;
	language?: string;
	files: string[];
	detail: string;
};

export type HashedCapture = {
	target: CaptureTarget;
	file: string;
	sha256: string;
};

const percentDigits = 2;

export function analyzeCapture(
	png: Buffer,
	deviceScaleFactor: number,
): { kind: FlagKind; detail: string }[] {
	const { width, height, data } = PNG.sync.read(png);
	const background = mostFrequentColor(data, width * height);
	const share = background.count / (width * height);
	const flags: { kind: FlagKind; detail: string }[] = [];
	const shareDetail = `share ${(share * 100).toFixed(percentDigits)} %`;
	if (share >= flagThresholds.monochromeShare) {
		flags.push({ kind: "monochrome", detail: shareDetail });
	} else if (share >= flagThresholds.emptyShare) {
		flags.push({ kind: "empty", detail: shareDetail });
	}
	const band = flagThresholds.edgeBandCssPixels * deviceScaleFactor;
	const rows = edgeRows(data, width, height, band, background.color);
	if (rows.left > 0 || rows.right > 0) {
		const sides = [
			rows.left > 0 ? `${describeRows(rows.left)} on the left` : undefined,
			rows.right > 0 ? `${describeRows(rows.right)} on the right` : undefined,
		].filter((side) => side !== undefined);
		flags.push({ kind: "edge", detail: sides.join(", ") });
	}
	return flags;
}

export function captureFlags(
	target: CaptureTarget,
	file: string,
	png: Buffer,
): Flag[] {
	return analyzeCapture(png, target.device.deviceScaleFactor).map(
		({ kind, detail }) => ({
			kind,
			useCase: target.path,
			device: target.device.label,
			theme: target.theme,
			language: target.language,
			files: [file],
			detail,
		}),
	);
}

export function pairFlags(captures: readonly HashedCapture[]): Flag[] {
	return [
		...equalPairs(
			captures,
			"identical-theme",
			themes,
			(target) => target.theme,
			(target) => ({ language: target.language }),
		),
		...equalPairs(
			captures,
			"identical-language",
			languages,
			(target) => target.language,
			(target) => ({ theme: target.theme }),
		),
	];
}

export function countFlags(flags: readonly Flag[]): Record<FlagKind, number> {
	return Object.fromEntries(
		flagKinds.map((kind) => [
			kind,
			flags.filter((flag) => flag.kind === kind).length,
		]),
	) as Record<FlagKind, number>;
}

function equalPairs(
	captures: readonly HashedCapture[],
	kind: "identical-theme" | "identical-language",
	values: readonly string[],
	variantOf: (target: CaptureTarget) => string,
	fixedOf: (target: CaptureTarget) => { theme?: string; language?: string },
): Flag[] {
	const groups = new Map<string, HashedCapture[]>();
	for (const capture of captures) {
		const { target } = capture;
		const key = `${target.path}\n${target.device.slug}\n${JSON.stringify(fixedOf(target))}`;
		groups.set(key, [...(groups.get(key) ?? []), capture]);
	}
	const unit = kind === "identical-theme" ? "themes" : "languages";
	return [...groups.values()]
		.filter(
			(members) =>
				members.length === values.length &&
				members.every((member) => member.sha256 === members[0].sha256),
		)
		.map((members) => {
			const ordered = members.toSorted(
				(left, right) =>
					values.indexOf(variantOf(left.target)) -
					values.indexOf(variantOf(right.target)),
			);
			const { target } = ordered[0];
			return {
				kind,
				useCase: target.path,
				device: target.device.label,
				...fixedOf(target),
				files: ordered.map((member) => member.file),
				detail: `identical across ${unit}`,
			};
		});
}

function mostFrequentColor(
	data: Buffer,
	pixelCount: number,
): { color: number; count: number } {
	const counts = new Map<number, number>();
	let runColor = -1;
	let runLength = 0;
	for (let pixel = 0; pixel < pixelCount; pixel += 1) {
		const color = colorAt(data, pixel);
		if (color === runColor) {
			runLength += 1;
			continue;
		}
		counts.set(runColor, (counts.get(runColor) ?? 0) + runLength);
		runColor = color;
		runLength = 1;
	}
	counts.set(runColor, (counts.get(runColor) ?? 0) + runLength);
	counts.delete(-1);
	let best = { color: -1, count: 0 };
	for (const [color, count] of counts) {
		if (count > best.count) {
			best = { color, count };
		}
	}
	return best;
}

function edgeRows(
	data: Buffer,
	width: number,
	height: number,
	band: number,
	background: number,
): { left: number; right: number } {
	const rows = { left: 0, right: 0 };
	for (let row = 0; row < height; row += 1) {
		const touchesLeft = touches(data, row * width, 0, band, background);
		const touchesRight = touches(
			data,
			row * width,
			width - band,
			width,
			background,
		);
		if (touchesLeft && !touchesRight) {
			rows.left += 1;
		} else if (touchesRight && !touchesLeft) {
			rows.right += 1;
		}
	}
	return rows;
}

function touches(
	data: Buffer,
	rowStart: number,
	from: number,
	to: number,
	background: number,
): boolean {
	for (let column = from; column < to; column += 1) {
		if (colorAt(data, rowStart + column) !== background) {
			return true;
		}
	}
	return false;
}

function colorAt(data: Buffer, pixel: number): number {
	const offset = pixel * 4;
	return (data[offset] << 16) | (data[offset + 1] << 8) | data[offset + 2];
}

function describeRows(count: number): string {
	return `${count} ${count === 1 ? "row" : "rows"}`;
}
