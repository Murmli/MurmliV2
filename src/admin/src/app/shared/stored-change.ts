import { HttpErrorResponse } from "@angular/common/http";
import { firstValueFrom, type Observable } from "rxjs";
import { hasProblemType } from "./problem-type";

/** Why a change was not stored. */
export type ChangeFailure =
	| "rejected"
	/** The page already shows what was stored in the meantime. */
	| "conflict"
	| "conflict-not-loaded"
	| "failed"
	| "outcome-unknown";

export interface StoredChange<Refusal extends string> {
	readonly request: Observable<unknown>;
	readonly conflictTypes: readonly string[];
	/** Loads the state again, false if that failed. */
	readonly refresh: () => Promise<boolean>;
	/** Whether the state last loaded holds the change. */
	readonly isStored: () => boolean;
	/** Null for an error that is no refusal. */
	readonly readRefusal?: (error: unknown) => Refusal | null;
}

export async function storeChange<Refusal extends string = never>({
	request,
	conflictTypes,
	refresh,
	isStored,
	readRefusal,
}: StoredChange<Refusal>): Promise<"saved" | ChangeFailure | Refusal> {
	try {
		await firstValueFrom(request);
		await refresh();
		return "saved";
	} catch (error) {
		const refusal = readRefusal?.(error);
		if (refusal) {
			return refusal;
		}
		if (error instanceof HttpErrorResponse && error.status === 400) {
			return "rejected";
		}
		const isLoaded = await refresh();
		if (conflictTypes.some((type) => hasProblemType(error, type))) {
			return isLoaded ? "conflict" : "conflict-not-loaded";
		}
		if (!isLoaded) {
			return "outcome-unknown";
		}
		// The server may have stored the change although its answer got lost
		return isStored() ? "saved" : "failed";
	}
}
