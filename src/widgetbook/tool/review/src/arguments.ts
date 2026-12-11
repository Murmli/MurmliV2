import { parseArgs } from "node:util";
import { groups, type Selection } from "./groups.ts";

export type Arguments = { command: "run"; selection: Selection };

export type ArgumentsResult = Arguments | { error: string };

const groupNames: readonly string[] = groups.map((group) => group.name);

export const usage = `Usage: npm run review -- [--group <${groupNames.join("|")}> | --path-prefix <prefix>]`;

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
	const group = values.group;
	const pathPrefix = values["path-prefix"];
	if (group !== undefined && pathPrefix !== undefined) {
		return { error: "--group and --path-prefix cannot be combined." };
	}
	if (group !== undefined) {
		const matched = groups.find((candidate) => candidate.name === group);
		if (matched === undefined) {
			return { error: `--group must be one of ${groupNames.join(", ")}.` };
		}
		return { command: "run", selection: { group: matched.name } };
	}
	if (pathPrefix !== undefined) {
		if (
			pathPrefix === "" ||
			pathPrefix.startsWith("/") ||
			/\s/.test(pathPrefix)
		) {
			return {
				error:
					"--path-prefix must not be empty, start with / or contain whitespace.",
			};
		}
		return { command: "run", selection: { pathPrefix } };
	}
	return { command: "run", selection: { all: true } };
}

function parse(argv: readonly string[]) {
	return parseArgs({
		args: [...argv],
		options: {
			group: { type: "string" },
			"path-prefix": { type: "string" },
		},
		allowPositionals: true,
		strict: true,
	});
}
