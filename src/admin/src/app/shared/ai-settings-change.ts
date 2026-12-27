import { HttpErrorResponse } from "@angular/common/http";
import { firstValueFrom, type Observable } from "rxjs";
import { hasProblemType } from "./problem-type";

/** Why a change to the keys or models of the AI did not succeed. */
export type AiSettingsFailure<Refusal extends string> =
	/** The test at the provider did not pass. */
	| Refusal
	/** The provider gave no usable answer to the test. */
	| "unavailable"
	| "rejected"
	/** The list already holds what was stored in the meantime. */
	| "conflict"
	| "conflict-not-loaded"
	| "failed"
	| "outcome-unknown";

interface AiSettingsChange<Refusal extends string> {
	readonly request: Observable<unknown>;
	readonly refusalType: string;
	readonly refusals: readonly Refusal[];
	/** Stands for a refusal that only a newer version of the API knows. */
	readonly unknownRefusal: Refusal;
	readonly conflictType: string;
	/** Loads the list again, false if that failed. */
	readonly refresh: () => Promise<boolean>;
	/** Whether the list holds the change. */
	readonly isStored: () => boolean;
}

export async function changeAiSettings<Refusal extends string>({
	request,
	refusalType,
	refusals,
	unknownRefusal,
	conflictType,
	refresh,
	isStored,
}: AiSettingsChange<Refusal>): Promise<"saved" | AiSettingsFailure<Refusal>> {
	try {
		await firstValueFrom(request);
		await refresh();
		return "saved";
	} catch (error) {
		if (hasProblemType(error, refusalType)) {
			return (
				refusals.find((refusal) => refusal === error.error.reason) ??
				unknownRefusal
			);
		}
		if (hasProblemType(error, "ai-provider-unavailable")) {
			return "unavailable";
		}
		if (error instanceof HttpErrorResponse && error.status === 400) {
			return "rejected";
		}
		const isLoaded = await refresh();
		if (hasProblemType(error, conflictType)) {
			return isLoaded ? "conflict" : "conflict-not-loaded";
		}
		if (!isLoaded) {
			return "outcome-unknown";
		}
		// The server may have stored the change although its answer got lost
		return isStored() ? "saved" : "failed";
	}
}
