import { parseArgs } from "node:util";
import { groups, type Selection } from "./groups.ts";

export type Arguments = {
	command: "run";
	selection: Selection;
	workers: number;
};

const defaultWorkers = 3;
const maximumWorkers = 6;

export type ArgumentsResult = Arguments | { error: string };

const groupNames: readonly string[] = groups.map((group) => group.name);

export const usage = `Usage: npm run review -- [--group <${groupNames.join("|")}> | --path-prefix <prefix>] [--workers <1-${maximumWorkers}>]`;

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
	const workers = parseWorkers(values.workers);
	if (workers === undefined) {
		return {
			error: `--workers must be an integer from 1 to ${maximumWorkers}.`,
		};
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
		return { command: "run", selection: { group: matched.name }, workers };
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
		return { command: "run", selection: { pathPrefix }, workers };
	}
	return { command: "run", selection: { all: true }, workers };
}

function parseWorkers(value: string | undefined): number | undefined {
	if (value === undefined) {
		return defaultWorkers;
	}
	const workers = /^\d+$/.test(value) ? Number(value) : 0;
	return workers >= 1 && workers <= maximumWorkers ? workers : undefined;
}

function parse(argv: readonly string[]) {
	return parseArgs({
		args: [...argv],
		options: {
			group: { type: "string" },
			"path-prefix": { type: "string" },
			workers: { type: "string" },
		},
		allowPositionals: true,
		strict: true,
	});
}
