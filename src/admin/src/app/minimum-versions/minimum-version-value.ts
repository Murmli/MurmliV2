// The API refuses a larger one
const maximumNumber = 2 ** 31 - 1;

/** Null for a text that the API would refuse, such as one with a leading zero or a build number. */
export function readVersion(text: string): readonly number[] | null {
	if (!/^(0|[1-9]\d*)(\.(0|[1-9]\d*)){2}$/.test(text)) {
		return null;
	}
	const numbers = text.split(".").map(Number);
	return numbers.every((number) => number <= maximumNumber) ? numbers : null;
}

/** Whether versions that were supported no longer are. An unreadable old version excludes as few as none. */
export function excludesMoreVersions(
	oldVersion: string | null,
	newVersion: string | null,
): boolean {
	const oldNumbers = readVersion(oldVersion ?? "");
	const newNumbers = readVersion(newVersion ?? "");
	if (oldNumbers === null || newNumbers === null) {
		return newNumbers !== null;
	}
	const firstDifference = newNumbers
		.map((number, index) => number - oldNumbers[index])
		.find((difference) => difference !== 0);
	return firstDifference !== undefined && firstDifference > 0;
}

export function describeMinimumVersion(version: string | null): string {
	return version ?? "keine Mindestversion";
}

const platformNames = new Map([
	["android", "Android"],
	["ios", "iOS"],
]);

/** The key itself for a platform this page does not know yet. */
export function describePlatform(key: string): string {
	return platformNames.get(key) ?? key;
}

const stores = new Map([
	["android", "bei Google Play"],
	["ios", "im App Store"],
]);

/** Where the platform gets its updates. */
export function describeStore(platform: string): string {
	return stores.get(platform) ?? "im Store";
}
