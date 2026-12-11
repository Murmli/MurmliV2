import { readdir, readFile } from "node:fs/promises";
import { basename, join } from "node:path";
import type { Finding } from "./findings.ts";
import type { Flag } from "./flags.ts";
import type { GroupName } from "./groups.ts";
import { captureJobs } from "./jobs.ts";
import type { Manifest } from "./manifest.ts";
import type { ReportData } from "./report.ts";
import { captureFileName } from "./route.ts";

export async function readReportData(
	runFolder: string,
): Promise<{ data: ReportData; group: GroupName | null }> {
	const manifest = await readJson<Manifest>(runFolder, "manifest.json");
	const { flags } = await readJson<{ flags: Flag[] }>(runFolder, "flags.json");
	const autoFindings = await readJson<{
		group: GroupName | null;
		findings: Finding[];
	}>(runFolder, "auto-findings.json");
	const present = new Set(await readdir(join(runFolder, "captures")));
	const unstable = new Set(manifest.unstable.map(({ file }) => file));
	const captures = captureJobs(manifest.selection.useCases).flatMap(
		(target) => {
			const file = captureFileName(target);
			return present.has(file)
				? [
						{
							target,
							file,
							unstable: unstable.has(file),
							flags: flags
								.filter((flag) => flag.files.includes(file))
								.map((flag) => flag.kind),
						},
					]
				: [];
		},
	);
	return {
		data: {
			runFolderName: basename(runFolder),
			manifest,
			useCases: manifest.selection.useCases,
			captures,
			autoFindings: autoFindings.findings,
		},
		group: autoFindings.group,
	};
}

async function readJson<Value>(
	runFolder: string,
	name: string,
): Promise<Value> {
	return JSON.parse(await readFile(join(runFolder, name), "utf8")) as Value;
}
