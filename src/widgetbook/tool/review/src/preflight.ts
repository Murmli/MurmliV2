import { existsSync } from "node:fs";
import { join } from "node:path";
import { chromium } from "playwright";
import type { Locations } from "./locations.ts";

const requiredNodeMajor = 26;

export async function checkPrerequisites(
	locations: Locations,
): Promise<string[]> {
	const messages: string[] = [];
	const nodeMajor = Number(process.versions.node.split(".")[0]);
	if (nodeMajor < requiredNodeMajor) {
		messages.push(
			`Node ${process.versions.node} is too old: use Node ${requiredNodeMajor}, see tool/review/.nvmrc.`,
		);
	}
	if (!existsSync(chromium.executablePath())) {
		messages.push(
			"Chromium of the pinned Playwright is not installed: run npx playwright install chromium in src/widgetbook/tool/review.",
		);
	}
	if (
		!existsSync(
			join(locations.repositoryRoot, "src/app/lib/i18n/strings.g.dart"),
		)
	) {
		messages.push(
			"The generated files of src/app are missing: run fvm dart run build_runner build in src/app.",
		);
	}
	if (
		!existsSync(
			join(locations.widgetbookDirectory, ".dart_tool/package_config.json"),
		)
	) {
		messages.push(
			"The package config of src/widgetbook is missing: run fvm flutter pub get in src/widgetbook.",
		);
	}
	return messages;
}
