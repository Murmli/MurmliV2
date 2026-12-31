import type { AccountLockChange } from "./account";

export function describeLockChange({ isLocked }: AccountLockChange): string {
	return isLocked ? "Gesperrt" : "Aufgehoben";
}
