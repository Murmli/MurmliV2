import { readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";
import type { ReportOptions } from "./arguments.ts";
import {
	allocateIds,
	emptyFindingsFile,
	mergeAutoFindings,
	readFindingsFile,
	validateFindingsFile,
	writeFindingsFile,
} from "./findings.ts";
import type { GroupName } from "./groups.ts";
import { readKnownDecisions } from "./known-decisions.ts";
import { renderReport } from "./report.ts";
import { readReportData } from "./report-data.ts";
import { readStandard } from "./standard.ts";

const usageFailure = 2;
const validationFailure = 1;

export async function runReportCommand(
	options: ReportOptions,
): Promise<number> {
	let inputs: Awaited<ReturnType<typeof readInputs>>;
	try {
		inputs = await readInputs(options);
	} catch (error) {
		return fail(usageFailure, [errorMessage(error)]);
	}
	const { data, group, knownDecisions, standard } = inputs;
	if (!data.manifest.valid) {
		return fail(validationFailure, [
			`The run ${data.runFolderName} is invalid and cannot feed the findings file:`,
			...data.manifest.invalidReasons,
		]);
	}
	const knownDecisionIds = new Set(knownDecisions.map(({ id }) => id));
	let existing: unknown;
	try {
		existing = await readExistingFindings(options.findings, group);
	} catch (error) {
		return fail(validationFailure, [errorMessage(error)]);
	}
	const checked = validateFindingsFile(existing, knownDecisionIds);
	if (checked.file === undefined) {
		return fail(validationFailure, checked.problems);
	}
	if (checked.file.group !== group) {
		return fail(validationFailure, [
			`The findings file is for the group ${checked.file.group}, the run is for the group ${group}.`,
		]);
	}
	const merged = validateFindingsFile(
		allocateIds(mergeAutoFindings(checked.file, data.autoFindings)),
		knownDecisionIds,
	);
	if (merged.file === undefined) {
		return fail(validationFailure, merged.problems);
	}
	await writeFindingsFile(options.findings, merged.file);
	const reportFile = join(options.run, "report.html");
	await writeFile(
		reportFile,
		renderReport({
			...data,
			findingsContext: { file: merged.file, knownDecisions, standard },
		}),
	);
	const severities = Object.entries(
		Object.groupBy(merged.file.findings, ({ severity }) => severity),
	).map(([severity, findings]) => `${severity} ${findings?.length ?? 0}`);
	console.log(`report: ${reportFile}`);
	console.log(
		`findings: ${merged.file.findings.length}${severities.length === 0 ? "" : ` (${severities.join(", ")})`}`,
	);
	console.log(`unchecked candidates: ${merged.file.candidates.length}`);
	return 0;
}

async function readInputs(options: ReportOptions) {
	const { data, group } = await readReportData(options.run);
	if (group === null) {
		throw new Error("report needs a run of one group");
	}
	const knownDecisions = readKnownDecisions(
		await readText(options.knownDecisions, "known decisions file"),
	);
	const standard = readStandard(
		await readText(options.boardExcerpt, "board excerpt"),
	);
	return { data, group, knownDecisions, standard };
}

async function readText(path: string, description: string): Promise<string> {
	try {
		return await readFile(path, "utf8");
	} catch {
		throw new Error(`The ${description} ${path} cannot be read.`);
	}
}

async function readExistingFindings(
	path: string,
	group: GroupName,
): Promise<unknown> {
	try {
		return await readFindingsFile(path);
	} catch (error) {
		if (error instanceof Error && "code" in error && error.code === "ENOENT") {
			return emptyFindingsFile(group);
		}
		throw error;
	}
}

function fail(code: number, messages: readonly string[]): number {
	console.error(messages.join("\n"));
	return code;
}

function errorMessage(error: unknown): string {
	return error instanceof Error ? error.message : String(error);
}
