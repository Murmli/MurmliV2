import type { AiModelChoice } from "../shared/ai-model-text";

export interface AiActionModel {
	readonly actionKind: string;
	/** Null as long as nobody has entered one. */
	readonly model: AiModelChoice | null;
}

export interface AiActionModelChange {
	readonly actionKind: string;
	/** Null when the action had no model before. */
	readonly oldModel: AiModelChoice | null;
	readonly newModel: AiModelChoice;
	readonly changedAt: number;
	readonly changedBy: string | null;
}

export interface AiModelList {
	readonly appliesWithinSeconds: number;
	/** Every action the server knows. */
	readonly models: readonly AiActionModel[];
	/** The newest first. */
	readonly changes: readonly AiActionModelChange[];
}

export function isSameModel(
	first: AiModelChoice | null,
	second: AiModelChoice | null,
): boolean {
	return first?.provider === second?.provider && first?.model === second?.model;
}
