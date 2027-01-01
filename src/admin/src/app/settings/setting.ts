import type { SettingKind } from "../shared/setting-value-text";

/** Values and limits are text as in the database, only `storedValue` can be anything a person wrote there by hand. */
export interface Setting {
	readonly name: string;
	readonly kind: SettingKind;
	readonly minimum: string;
	readonly maximum: string;
	readonly value: string;
	readonly storedValue: string | null;
	readonly isValid: boolean;
}

export interface SettingList {
	readonly appliesWithinSeconds: number;
	readonly settings: readonly Setting[];
}
