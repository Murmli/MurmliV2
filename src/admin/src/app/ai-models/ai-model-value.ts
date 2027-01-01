import { containsAiKey } from "../shared/ai-key-prefix";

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
