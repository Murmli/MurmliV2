import { containsAiKey } from "../shared/ai-key-prefix";
import { describeProvider } from "../shared/ai-provider-text";
import type { AiModelChoice } from "./ai-model";

const maximumModelLength = 200;

/** Why the entry is no identifier of a model, null if it can be one. */
export function findModelError(
	model: string,
): "length" | "contains-key" | null {
	if (model === "" || model.length > maximumModelLength) {
		return "length";
	}
	return containsAiKey(model) ? "contains-key" : null;
}

export function describeModel(choice: AiModelChoice | null): string {
	return choice === null
		? "kein Modell"
		: `${choice.model} (${describeProvider(choice.provider)})`;
}
