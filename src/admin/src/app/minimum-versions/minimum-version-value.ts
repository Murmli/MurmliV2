// The API refuses a larger one
const maximumNumber = 2 ** 31 - 1;

/** False for a text that the API would refuse, such as one with a leading zero or a build number. */
export function isVersion(text: string): boolean {
	return (
		/^(0|[1-9]\d*)(\.(0|[1-9]\d*)){2}$/.test(text) &&
		text.split(".").every((number) => Number(number) <= maximumNumber)
	);
}

/** Whether versions that were supported no longer are. An unreadable old version excludes as few as none. */
export function excludesMoreVersions(
	oldVersion: string | null,
	newVersion: string | null,
): boolean {
	return (
		newVersion !== null &&
		isVersion(newVersion) &&
		(oldVersion === null ||
			!isVersion(oldVersion) ||
			newVersion.localeCompare(oldVersion, "de-DE", { numeric: true }) > 0)
	);
}

const stores = new Map([
	["android", "bei Google Play"],
	["ios", "im App Store"],
]);

/** Where the platform gets its updates. */
export function describeStore(platform: string): string {
	return stores.get(platform) ?? "im Store";
}
