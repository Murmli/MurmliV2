import type { Device } from "./devices.ts";

type ProbeState = {
	width: number;
	height: number;
	devicePixelRatio: number;
	brightness: string;
	locale: string;
	disableAnimations: boolean;
};

const number = "\\d+(?:\\.\\d+)?";

export function parseProbeText(lines: readonly string[]): ProbeState {
	const [width, height] = findValue(lines, "size", `${number}x${number}`)
		.split("x")
		.map(Number);
	return {
		width,
		height,
		devicePixelRatio: Number(findValue(lines, "dpr", number)),
		brightness: findValue(lines, "brightness", "\\w+"),
		locale: findValue(lines, "locale", "[\\w-]+"),
		disableAnimations:
			findValue(lines, "disableAnimations", "true|false") === "true",
	};
}

export function expectedProbeState(
	device: Device,
	theme: string,
	language: string,
): ProbeState {
	return {
		width: device.width,
		height: device.height,
		devicePixelRatio: device.addonPixelRatio,
		brightness: theme.toLowerCase(),
		locale: language,
		disableAnimations: true,
	};
}

export function probeMismatches(
	expected: ProbeState,
	actual: ProbeState,
): string[] {
	return (Object.keys(expected) as (keyof ProbeState)[])
		.filter((key) => expected[key] !== actual[key])
		.map((key) => `${key} expected ${expected[key]}, got ${actual[key]}`);
}

function findValue(
	lines: readonly string[],
	key: string,
	valuePattern: string,
): string {
	const pattern = new RegExp(`^${key}=(${valuePattern})$`);
	for (const line of lines) {
		const value = pattern.exec(line)?.[1];
		if (value !== undefined) {
			return value;
		}
	}
	throw new Error(`the probe shows no ${key} line`);
}
