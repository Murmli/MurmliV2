export type UseCase = { path: string; name: string };

export function parseUseCases(json: string): UseCase[] {
	const parsed: unknown = JSON.parse(json);
	if (!Array.isArray(parsed) || parsed.length === 0) {
		throw new Error("The use case list must be a non-empty array.");
	}
	const paths = new Set<string>();
	return parsed.map((entry: unknown) => {
		if (!isUseCase(entry)) {
			throw new Error("Every use case needs a non-empty string path and name.");
		}
		if (paths.has(entry.path)) {
			throw new Error(`The use case path ${entry.path} occurs twice.`);
		}
		paths.add(entry.path);
		return { path: entry.path, name: entry.name };
	});
}

export function countGeneratedUseCases(source: string): number {
	return source.split("WidgetbookUseCase(").length - 1;
}

function isUseCase(entry: unknown): entry is UseCase {
	if (typeof entry !== "object" || entry === null) {
		return false;
	}
	const { path, name } = entry as Record<string, unknown>;
	return (
		typeof path === "string" &&
		path !== "" &&
		typeof name === "string" &&
		name !== ""
	);
}
