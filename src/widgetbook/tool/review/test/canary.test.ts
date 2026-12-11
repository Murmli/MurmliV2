import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { describe, test } from "node:test";
import {
	canaryPaths,
	canaryResidue,
	installCanary,
	partitionUseCases,
	removeCanary,
} from "../src/canary.ts";
import { parseUseCases } from "../src/enumeration.ts";
import { unassignedPaths } from "../src/groups.ts";
import type { Locations } from "../src/locations.ts";

const realUseCases = parseUseCases(
	readFileSync(new URL("fixtures/use-cases.json", import.meta.url), "utf8"),
);
const canaryUseCases = Object.values(canaryPaths).map((path) => ({
	path,
	name: path.split("/").at(-1) ?? path,
}));

async function withLocations(
	body: (locations: Locations) => Promise<void>,
): Promise<void> {
	const root = await mkdtemp(join(tmpdir(), "review-canary-"));
	try {
		const locations: Locations = {
			toolDirectory: join(root, "tool"),
			widgetbookDirectory: root,
			repositoryRoot: root,
			webBuildDirectory: join(root, "build/review-web"),
			reviewOutputDirectory: join(root, "build/review"),
			generatedDirectoriesFile: join(root, "main.directories.g.dart"),
			canarySourceFile: join(root, "canary_use_cases.dart"),
			canaryTargetFile: join(root, "lib/use_cases/review/canary.g.dart"),
			canaryTargetDirectory: join(root, "lib/use_cases/review"),
			lockFile: join(root, "build/review/.lock"),
		};
		await mkdir(join(root, "lib/use_cases"), { recursive: true });
		await writeFile(locations.canarySourceFile, "// canary source");
		await writeFile(
			locations.generatedDirectoriesFile,
			"final directories = [];",
		);
		await body(locations);
	} finally {
		await rm(root, { recursive: true, force: true });
	}
}

describe("partitionUseCases", () => {
	test("the four canary paths are split from the 164 real use cases", () => {
		const { canary, real } = partitionUseCases([
			...realUseCases,
			...canaryUseCases,
		]);

		assert.deepEqual(canary, canaryUseCases);
		assert.deepEqual(real, realUseCases);
	});
});

describe("unassignedPaths", () => {
	test("canary use cases do not count as use cases without a group", () => {
		assert.deepEqual(unassignedPaths(canaryUseCases), []);
	});
});

describe("canary files", () => {
	test("install copies the source into the target and remove deletes it with the empty directory", async () => {
		await withLocations(async (locations) => {
			await installCanary(locations);
			assert.equal(
				readFileSync(locations.canaryTargetFile, "utf8"),
				"// canary source",
			);

			assert.equal(await removeCanary(locations), true);

			assert.equal(existsSync(locations.canaryTargetDirectory), false);
		});
	});

	test("remove reports false when no canary exists", async () => {
		await withLocations(async (locations) => {
			assert.equal(await removeCanary(locations), false);
		});
	});

	test("remove keeps a directory that still holds another file", async () => {
		await withLocations(async (locations) => {
			await installCanary(locations);
			await writeFile(join(locations.canaryTargetDirectory, "other.dart"), "");

			assert.equal(await removeCanary(locations), true);

			assert.equal(existsSync(locations.canaryTargetDirectory), true);
		});
	});
});

describe("canaryResidue", () => {
	test("a clean tree has no residue", async () => {
		await withLocations(async (locations) => {
			assert.equal(await canaryResidue(locations), undefined);
		});
	});

	test("a file in the canary directory is residue", async () => {
		await withLocations(async (locations) => {
			await installCanary(locations);

			assert.equal(
				await canaryResidue(locations),
				"canary left in the generated tree",
			);
		});
	});

	test("a canary entry in the generated directories file is residue", async () => {
		await withLocations(async (locations) => {
			await writeFile(
				locations.generatedDirectoriesFile,
				"import 'use_cases/review/canary_use_cases.g.dart';",
			);

			assert.equal(
				await canaryResidue(locations),
				"canary left in the generated tree",
			);
		});
	});
});
