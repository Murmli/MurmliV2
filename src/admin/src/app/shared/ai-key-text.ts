interface KeyName {
	readonly name: string;
	readonly lastCharacters: string;
}

export interface KeyChange extends KeyName {
	/** Null when the change added the key. */
	readonly oldPosition: number | null;
	/** Null when the change removed the key. */
	readonly newPosition: number | null;
}

export function describeLastCharacters(lastCharacters: string): string {
	return `…${lastCharacters}`;
}

export function describeKey({ name, lastCharacters }: KeyName): string {
	return `${name} (${describeLastCharacters(lastCharacters)})`;
}

export function describePosition(position: number | null): string {
	return position === null ? "kein Eintrag" : `Position ${position}`;
}

export function describeKeyChange(change: KeyChange): string {
	const key = describeKey(change);
	if (change.oldPosition === null) {
		return `Angelegt: ${key}`;
	}
	return change.newPosition === null
		? `Entfernt: ${key}`
		: `Verschoben: ${key}`;
}
