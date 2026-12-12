import { readFileSync } from "node:fs";

export function readConsoleFixture(name: string): string {
	return readFileSync(
		new URL(`fixtures/console/${name}`, import.meta.url),
		"utf8",
	)
		.replaceAll("\r\n", "\n")
		.trimEnd();
}
