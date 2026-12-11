import type { Device } from "./devices.ts";

export type CaptureTarget = {
	path: string;
	device: Device;
	theme: string;
	language: string;
};

export function routeFor(target: CaptureTarget): string {
	return `#/?path=${target.path}&preview&viewport=${group(target.device.label)}&theme=${group(target.theme)}&language=${group(target.language)}`;
}

function group(label: string): string {
	return encodeURIComponent(`{name:${encodeURIComponent(label)}}`);
}
