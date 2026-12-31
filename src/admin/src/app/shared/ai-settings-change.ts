import { hasProblemType } from "./problem-type";
import {
	type ChangeFailure,
	type StoredChange,
	storeChange,
} from "./stored-change";

/** Why a change to the keys or models of the AI did not succeed. */
export type AiSettingsFailure<Refusal extends string> =
	/** The test at the provider did not pass. */
	| Refusal
	/** The provider gave no usable answer to the test. */
	| "unavailable"
	| ChangeFailure;

interface AiSettingsChange<Refusal extends string>
	extends Omit<StoredChange<Refusal>, "readRefusal"> {
	readonly refusalType: string;
	readonly refusals: readonly Refusal[];
	/** Stands for a refusal that only a newer version of the API knows. */
	readonly unknownRefusal: Refusal;
}

export function changeAiSettings<Refusal extends string>({
	refusalType,
	refusals,
	unknownRefusal,
	...change
}: AiSettingsChange<Refusal>): Promise<"saved" | AiSettingsFailure<Refusal>> {
	return storeChange<Refusal | "unavailable">({
		...change,
		readRefusal: (error) => {
			if (hasProblemType(error, refusalType)) {
				return (
					refusals.find((refusal) => refusal === error.error.reason) ??
					unknownRefusal
				);
			}
			return hasProblemType(error, "ai-provider-unavailable")
				? "unavailable"
				: null;
		},
	});
}
