import { readFile, rename, writeFile } from "node:fs/promises";
import { type GroupName, groups } from "./groups.ts";

const categories = [
	"technical",
	"design-basis",
	"material-3",
	"consistency",
	"use-case-quality",
] as const;

const severities = ["blocker", "should", "polish"] as const;

export type Category = (typeof categories)[number];

export type Severity = (typeof severities)[number];

export type Evidence = {
	useCase: string;
	device: string;
	theme: string;
	language: string;
	screenshot: string;
	run: string;
};

export type Finding = {
	id?: string;
	origin: "auto" | "agent";
	fingerprint?: string;
	category: Category;
	severity: Severity;
	title: string;
	standard: { source: string; reference: string };
	evidence: Evidence[];
	recommendation: string;
};

export type KnownDecisionMatch = {
	knownDecision: string;
	useCases: string[];
	note: string;
	fingerprint?: string;
};

export type Dismissal = {
	fingerprint: string;
	reason: string;
};

export type FindingsFile = {
	schemaVersion: 1;
	group: GroupName;
	prefix: string;
	counters: Record<string, number>;
	findings: Finding[];
	candidates: Finding[];
	knownDecisionMatches: KnownDecisionMatch[];
	dismissals: Dismissal[];
};

type JsonObject = Record<string, unknown>;

const evidenceKeys = [
	"useCase",
	"device",
	"theme",
	"language",
	"screenshot",
	"run",
] as const;

export function emptyFindingsFile(group: GroupName): FindingsFile {
	const { idPrefix } = groups.find((entry) => entry.name === group) ?? {
		idPrefix: "",
	};
	return {
		schemaVersion: 1,
		group,
		prefix: idPrefix,
		counters: { [idPrefix]: 0 },
		findings: [],
		candidates: [],
		knownDecisionMatches: [],
		dismissals: [],
	};
}

export function validateFindingsFile(
	value: unknown,
	knownDecisionIds: ReadonlySet<string>,
): { file?: FindingsFile; problems: string[] } {
	const problems: string[] = [];
	if (!isRecord(value)) {
		return { problems: ["the findings file is not a JSON object"] };
	}
	if (value.schemaVersion !== 1) {
		problems.push("schemaVersion must be 1");
	}
	const group = groups.find((entry) => entry.name === value.group);
	if (group === undefined) {
		problems.push(`group "${String(value.group)}" is not a known group`);
	} else if (value.prefix !== group.idPrefix) {
		problems.push(`prefix must be ${group.idPrefix} for group ${group.name}`);
	}
	const counter = readCounter(value.counters, group?.idPrefix, problems);
	const fingerprints = new Map<string, string>();
	const claim = (fingerprint: unknown, location: string): void => {
		if (typeof fingerprint !== "string" || fingerprint === "") {
			return;
		}
		const claimedBy = fingerprints.get(fingerprint);
		if (claimedBy === undefined) {
			fingerprints.set(fingerprint, location);
		} else {
			problems.push(
				`${location}: fingerprint "${fingerprint}" is already used by ${claimedBy}`,
			);
		}
	};
	const seenIds = new Set<string>();
	listOf(value.findings, "findings", problems).forEach((item, index) => {
		const location = `findings[${index}]`;
		checkFinding(item, location, problems);
		if (!isRecord(item)) {
			return;
		}
		claim(item.fingerprint, location);
		if (item.id !== undefined) {
			checkId(item.id, location, group?.idPrefix, counter, seenIds, problems);
		}
	});
	listOf(value.candidates, "candidates", problems).forEach((item, index) => {
		const location = `candidates[${index}]`;
		checkFinding(item, location, problems);
		if (!isRecord(item)) {
			return;
		}
		claim(item.fingerprint, location);
		if (item.id !== undefined) {
			problems.push(`${location}: a candidate must not have an id`);
		}
		if (item.origin !== "auto") {
			problems.push(`${location}: a candidate must have origin auto`);
		}
	});
	listOf(value.knownDecisionMatches, "knownDecisionMatches", problems).forEach(
		(item, index) => {
			const location = `knownDecisionMatches[${index}]`;
			if (!isRecord(item)) {
				problems.push(`${location} is not an object`);
				return;
			}
			if (
				typeof item.knownDecision !== "string" ||
				!knownDecisionIds.has(item.knownDecision)
			) {
				problems.push(
					`${location}: unknown known decision "${String(item.knownDecision)}"`,
				);
			}
			if (
				!Array.isArray(item.useCases) ||
				!item.useCases.every((useCase) => isText(useCase))
			) {
				problems.push(`${location}: useCases must be a list of use case paths`);
			}
			requireText(item, "note", location, problems);
			if (item.fingerprint !== undefined) {
				requireText(item, "fingerprint", location, problems);
				claim(item.fingerprint, location);
			}
		},
	);
	listOf(value.dismissals, "dismissals", problems).forEach((item, index) => {
		const location = `dismissals[${index}]`;
		if (!isRecord(item)) {
			problems.push(`${location} is not an object`);
			return;
		}
		requireText(item, "fingerprint", location, problems);
		requireText(item, "reason", location, problems);
		claim(item.fingerprint, location);
	});
	return problems.length === 0
		? { file: value as unknown as FindingsFile, problems }
		: { problems };
}

export function allocateIds(file: FindingsFile): FindingsFile {
	let counter = file.counters[file.prefix] ?? 0;
	const findings = file.findings.map((finding) => {
		if (finding.id !== undefined) {
			return finding;
		}
		counter += 1;
		return {
			...finding,
			id: `${file.prefix}-${String(counter).padStart(2, "0")}`,
		};
	});
	return {
		...file,
		counters: { ...file.counters, [file.prefix]: counter },
		findings,
	};
}

export function mergeAutoFindings(
	file: FindingsFile,
	autoFindings: readonly Finding[],
): FindingsFile {
	const decided = new Set([
		...file.knownDecisionMatches.flatMap((match) => match.fingerprint ?? []),
		...file.dismissals.map((dismissal) => dismissal.fingerprint),
	]);
	const findings = [...file.findings];
	const candidates = [...file.candidates];
	for (const automatic of autoFindings) {
		const { fingerprint } = automatic;
		if (fingerprint === undefined) {
			throw new Error("An automatic finding needs a fingerprint.");
		}
		if (decided.has(fingerprint)) {
			continue;
		}
		const findingIndex = findings.findIndex(
			(finding) => finding.fingerprint === fingerprint,
		);
		const candidateIndex = candidates.findIndex(
			(candidate) => candidate.fingerprint === fingerprint,
		);
		if (findingIndex >= 0) {
			if (findings[findingIndex].origin === "auto") {
				findings[findingIndex] = {
					...findings[findingIndex],
					evidence: automatic.evidence,
				};
			}
		} else if (candidateIndex >= 0) {
			candidates[candidateIndex] = {
				...candidates[candidateIndex],
				evidence: automatic.evidence,
			};
		} else if (automatic.category === "technical") {
			findings.push(automatic);
		} else {
			candidates.push(automatic);
		}
	}
	return { ...file, findings, candidates };
}

export async function readFindingsFile(path: string): Promise<unknown> {
	const text = await readFile(path, "utf8");
	try {
		return JSON.parse(text);
	} catch (error) {
		throw new Error(
			`${path} is not valid JSON: ${error instanceof Error ? error.message : String(error)}`,
		);
	}
}

export async function writeFindingsFile(
	path: string,
	file: FindingsFile,
): Promise<void> {
	const temporaryPath = `${path}.tmp`;
	await writeFile(temporaryPath, `${JSON.stringify(file, null, 2)}\n`);
	await rename(temporaryPath, path);
}

function readCounter(
	counters: unknown,
	prefix: string | undefined,
	problems: string[],
): number | undefined {
	if (!isRecord(counters)) {
		problems.push("counters must be an object");
		return undefined;
	}
	for (const [name, count] of Object.entries(counters)) {
		if (!Number.isInteger(count) || (count as number) < 0) {
			problems.push(`counters.${name} must be a non-negative integer`);
		}
	}
	if (prefix === undefined) {
		return undefined;
	}
	const counter = counters[prefix];
	if (!Number.isInteger(counter) || (counter as number) < 0) {
		problems.push(`counters.${prefix} is missing`);
		return undefined;
	}
	return counter as number;
}

function checkId(
	id: unknown,
	location: string,
	prefix: string | undefined,
	counter: number | undefined,
	seenIds: Set<string>,
	problems: string[],
): void {
	if (typeof id !== "string" || prefix === undefined) {
		problems.push(`${location}: id must be a string`);
		return;
	}
	const number = new RegExp(`^${prefix}-([0-9]{2,})$`).exec(id)?.[1];
	if (number === undefined) {
		problems.push(
			`${location}: id "${id}" does not have the form ${prefix}-NN`,
		);
		return;
	}
	if (counter !== undefined && Number(number) > counter) {
		problems.push(
			`${location}: id "${id}" is above counters.${prefix} (${counter})`,
		);
	}
	if (seenIds.has(id)) {
		problems.push(`${location}: id "${id}" is used twice`);
	}
	seenIds.add(id);
}

function checkFinding(
	item: unknown,
	location: string,
	problems: string[],
): void {
	if (!isRecord(item)) {
		problems.push(`${location} is not an object`);
		return;
	}
	if (item.origin !== "auto" && item.origin !== "agent") {
		problems.push(`${location}: origin must be auto or agent`);
	}
	if (item.origin === "auto") {
		requireText(item, "fingerprint", location, problems);
	}
	if (!categories.some((category) => category === item.category)) {
		problems.push(
			`${location}: category "${String(item.category)}" is invalid`,
		);
	}
	if (!severities.some((severity) => severity === item.severity)) {
		problems.push(
			`${location}: severity "${String(item.severity)}" is invalid`,
		);
	}
	if (item.category === "technical" && item.severity !== "blocker") {
		problems.push(
			`${location}: a technical finding must have severity blocker`,
		);
	}
	requireText(item, "title", location, problems);
	requireText(item, "recommendation", location, problems);
	if (isRecord(item.standard)) {
		requireText(item.standard, "source", `${location}.standard`, problems);
		requireText(item.standard, "reference", `${location}.standard`, problems);
	} else {
		problems.push(`${location}: standard with source and reference is missing`);
	}
	if (!Array.isArray(item.evidence) || item.evidence.length === 0) {
		problems.push(`${location}: evidence needs at least one entry`);
		return;
	}
	item.evidence.forEach((entry: unknown, index) => {
		const entryLocation = `${location}.evidence[${index}]`;
		if (!isRecord(entry)) {
			problems.push(`${entryLocation} is not an object`);
			return;
		}
		for (const key of evidenceKeys) {
			requireText(entry, key, entryLocation, problems);
		}
	});
}

function listOf(value: unknown, name: string, problems: string[]): unknown[] {
	if (Array.isArray(value)) {
		return value;
	}
	problems.push(`${name} must be a list`);
	return [];
}

function requireText(
	record: JsonObject,
	key: string,
	location: string,
	problems: string[],
): void {
	if (!isText(record[key])) {
		problems.push(`${location}: ${key} is missing`);
	}
}

function isText(value: unknown): value is string {
	return typeof value === "string" && value.trim() !== "";
}

function isRecord(value: unknown): value is JsonObject {
	return typeof value === "object" && value !== null && !Array.isArray(value);
}
