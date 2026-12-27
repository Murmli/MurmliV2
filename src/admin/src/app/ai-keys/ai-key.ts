export interface AiKey {
	readonly id: string;
	readonly provider: string;
	readonly name: string;
	readonly lastCharacters: string;
	/** False once the certificate that encrypts the keys is another one. */
	readonly isReadable: boolean;
}

export interface AiKeyChange {
	readonly provider: string;
	readonly name: string;
	readonly lastCharacters: string;
	/** Null when the change added the key. */
	readonly oldPosition: number | null;
	/** Null when the change removed the key. */
	readonly newPosition: number | null;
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
