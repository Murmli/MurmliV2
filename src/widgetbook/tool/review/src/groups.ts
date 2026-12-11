import { isCanaryPath } from "./canary.ts";
import type { UseCase } from "./enumeration.ts";

export type GroupName =
	| "foundations"
	| "atoms"
	| "lists"
	| "navigation"
	| "shopping";

type Group = {
	name: GroupName;
	idPrefix: "FOU" | "ATO" | "LST" | "NAV" | "SHP";
	pathPrefixes: readonly string[];
};

export type Selection =
	| { group: GroupName }
	| { pathPrefix: string }
	| { all: true };

// atoms claims all of components/ and therefore has to stay last
export const groups: readonly Group[] = [
	{ name: "foundations", idPrefix: "FOU", pathPrefixes: ["foundations/"] },
	{
		name: "lists",
		idPrefix: "LST",
		pathPrefixes: [
			"components/lists/",
			"components/sections/",
			"components/tiles/",
		],
	},
	{
		name: "navigation",
		idPrefix: "NAV",
		pathPrefixes: [
			"components/navigation/",
			"components/motion/",
			"components/dialogs/",
			"components/sheets/",
		],
	},
	{
		name: "shopping",
		idPrefix: "SHP",
		pathPrefixes: ["features/shopping-list/"],
	},
	{ name: "atoms", idPrefix: "ATO", pathPrefixes: ["components/"] },
];

export function groupOf(path: string): GroupName | undefined {
	return groups.find((group) =>
		group.pathPrefixes.some((prefix) => path.startsWith(prefix)),
	)?.name;
}

export function unassignedPaths(useCases: readonly UseCase[]): string[] {
	return useCases
		.map((useCase) => useCase.path)
		.filter((path) => !isCanaryPath(path) && groupOf(path) === undefined);
}

export function selectUseCases(
	useCases: readonly UseCase[],
	selection: Selection,
): UseCase[] {
	if ("group" in selection) {
		return useCases.filter(
			(useCase) => groupOf(useCase.path) === selection.group,
		);
	}
	if ("pathPrefix" in selection) {
		return useCases.filter((useCase) =>
			useCase.path.startsWith(selection.pathPrefix),
		);
	}
	return [...useCases];
}
