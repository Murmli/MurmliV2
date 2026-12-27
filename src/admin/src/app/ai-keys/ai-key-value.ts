import { containsAiKey } from "../shared/ai-key-prefix";
import type { AiKey, AiKeyChange } from "./ai-key";

/** What a person enters. The key is secret and never leaves the form except in the body of the request. */
export interface AiKeyDraft {
	readonly provider: string;
	readonly name: string;
	readonly key: string;
}

const maximumNameLength = 100;

/** 20 to 500 printable ASCII characters, neither space nor comma nor double quote. */
export function isKey(entry: string): boolean {
	return /^[!#-+\--~]{20,500}$/.test(entry);
}

/** Why the entry is no name, null if it is one. */
export function findNameError(
	name: string,
	key: string,
): "length" | "contains-key" | null {
	if (name === "" || name.length > maximumNameLength) {
		return "length";
	}
	// The first characters of a key typed by hand can be part of any name
	return containsAiKey(name) ||
		(isKey(key) && name.toLowerCase().includes(key.toLowerCase()))
		? "contains-key"
		: null;
}

export function readLastCharacters(key: string): string {
	return key.slice(-4);
}

export function describeLastCharacters(lastCharacters: string): string {
	return `…${lastCharacters}`;
}

export function describeKey({
	name,
	lastCharacters,
}: Pick<AiKey, "name" | "lastCharacters">): string {
	return `${name} (${describeLastCharacters(lastCharacters)})`;
}

export function describePosition(position: number | null): string {
	return position === null ? "kein Eintrag" : `Position ${position}`;
}

export function describeChange(change: AiKeyChange): string {
	const key = describeKey(change);
	if (change.oldPosition === null) {
		return `Angelegt: ${key}`;
	}
	return change.newPosition === null
		? `Entfernt: ${key}`
		: `Verschoben: ${key}`;
}
