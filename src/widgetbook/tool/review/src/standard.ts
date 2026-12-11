export type Standard =
	| {
			kind: "board";
			retrieved: string;
			source: string;
			version: string;
			images: string;
	  }
	| { kind: "fallback"; retrieved: string; reason: string };

const frontmatterKeys = [
	"status",
	"retrieved",
	"source",
	"version",
	"images",
	"reason",
] as const;

const datePattern = /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/;

export function readStandard(markdown: string): Standard {
	const values = readFrontmatter(markdown);
	const { status, retrieved, source, version, images, reason } = values;
	if (!datePattern.test(retrieved)) {
		throw new Error(`The retrieved date "${retrieved}" is not YYYY-MM-DD.`);
	}
	if (status === "board") {
		return { kind: "board", retrieved, source, version, images };
	}
	if (status === "fallback") {
		if (reason === "-") {
			throw new Error("A fallback standard needs a reason.");
		}
		return { kind: "fallback", retrieved, reason };
	}
	throw new Error(`The status "${status}" is neither board nor fallback.`);
}

export function describeStandard(standard: Standard): string {
	return standard.kind === "board"
		? `Maßstab: Board „Design-Basis“ (Auszug vom ${standard.retrieved}, Version ${standard.version}) und Material 3`
		: `Maßstab: Token-Dateien (src/app/lib/app/ui_kit/foundations) und Material 3, weil das Board nicht lesbar war (${standard.reason})`;
}

function readFrontmatter(
	markdown: string,
): Record<(typeof frontmatterKeys)[number], string> {
	const lines = markdown.split(/\r?\n/);
	const start = lines.indexOf("---");
	const end = start < 0 ? -1 : lines.indexOf("---", start + 1);
	if (end < 0) {
		throw new Error("The board excerpt has no frontmatter.");
	}
	const entries = new Map<string, string>();
	for (const line of lines.slice(start + 1, end)) {
		const separator = line.indexOf(": ");
		if (separator > 0) {
			entries.set(line.slice(0, separator), line.slice(separator + 2).trim());
		}
	}
	return Object.fromEntries(
		frontmatterKeys.map((key) => {
			const value = entries.get(key);
			if (value === undefined || value === "") {
				throw new Error(`The board excerpt frontmatter has no ${key}.`);
			}
			return [key, value];
		}),
	) as Record<(typeof frontmatterKeys)[number], string>;
}
