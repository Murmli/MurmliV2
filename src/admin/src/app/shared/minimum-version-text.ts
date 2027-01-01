const platformNames = new Map([
	["android", "Android"],
	["ios", "iOS"],
]);

/** The key itself for a platform this page does not know yet. */
export function describePlatform(key: string): string {
	return platformNames.get(key) ?? key;
}

export function describeMinimumVersion(version: string | null): string {
	return version ?? "keine Mindestversion";
}
