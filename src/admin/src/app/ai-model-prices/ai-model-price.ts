import type {
	AiModelPriceState,
	PriceChange,
} from "../shared/ai-model-price-text";

export interface AiModelPrice {
	readonly id: string;
	readonly model: string;
	readonly state: AiModelPriceState;
}

export interface AiModelPriceChange extends PriceChange {
	readonly model: string;
	readonly changedAt: number;
	readonly changedBy: string | null;
}

export interface AiModelPriceList {
	/** Sorted by model, the newest day of a model first. */
	readonly prices: readonly AiModelPrice[];
	/** The newest first, also those of models without a price. */
	readonly changes: readonly AiModelPriceChange[];
	readonly answeredModels: readonly string[];
	readonly configuredModels: readonly string[];
}

export function isSameState(
	first: AiModelPriceState,
	second: AiModelPriceState,
): boolean {
	return (
		first.validFrom === second.validFrom &&
		first.inputPerMillionTokens === second.inputPerMillionTokens &&
		first.outputPerMillionTokens === second.outputPerMillionTokens
	);
}
