import type { KeyChange } from "../shared/ai-key-text";

export interface AiKey {
	readonly id: string;
	readonly provider: string;
	readonly name: string;
	readonly lastCharacters: string;
	/** False once the certificate that encrypts the keys is another one. */
	readonly isReadable: boolean;
}

export interface AiKeyChange extends KeyChange {
	readonly provider: string;
	readonly changedAt: number;
	readonly changedBy: string | null;
}

export interface AiKeyList {
	readonly appliesWithinSeconds: number;
	/** Sorted by provider, those of a provider in the order of their use. */
	readonly keys: readonly AiKey[];
	/** The newest first. */
	readonly changes: readonly AiKeyChange[];
}

export function moveKey(
	keys: readonly AiKey[],
	from: number,
	to: number,
): readonly AiKey[] {
	const moved = keys.filter((_, index) => index !== from);
	moved.splice(to, 0, keys[from]);
	return moved;
}
