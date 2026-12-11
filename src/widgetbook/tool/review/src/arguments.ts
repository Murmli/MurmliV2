import { parseArgs } from "node:util";

export type Arguments = { command: "run"; pathPrefix: string };

export type ArgumentsResult = Arguments | { error: string };

export const usage = "Usage: npm run review -- --path-prefix <prefix>";

export function parseArguments(argv: readonly string[]): ArgumentsResult {
	let parsed: ReturnType<typeof parse>;
	try {
		parsed = parse(argv);
	} catch (error) {
		return { error: error instanceof Error ? error.message : String(error) };
	}
	const { positionals, values } = parsed;
	if (positionals.length !== 1 || positionals[0] !== "run") {
		return { error: "The only command is run." };
	}
	const pathPrefix = values["path-prefix"];
	if (
		pathPrefix === undefined ||
		pathPrefix === "" ||
		pathPrefix.startsWith("/") ||
		/\s/.test(pathPrefix)
	) {
		return {
			error:
				"--path-prefix is required and must not be empty, start with / or contain whitespace.",
		};
	}
	return { command: "run", pathPrefix };
}

function parse(argv: readonly string[]) {
	return parseArgs({
		args: [...argv],
		options: { "path-prefix": { type: "string" } },
		allowPositionals: true,
		strict: true,
	});
}
