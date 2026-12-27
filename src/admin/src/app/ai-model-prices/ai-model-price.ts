/** Both amounts in US dollars. */
export interface AiModelPriceState {
	/** The first German day as yyyy-MM-dd. */
	readonly validFrom: string;
	readonly inputPerMillionTokens: number;
	readonly outputPerMillionTokens: number;
}

export interface AiModelPrice {
	readonly id: string;
	readonly model: string;
	readonly state: AiModelPriceState;
}

export interface AiModelPriceChange {
	readonly model: string;
	/** Null when the change created the price. */
	readonly oldState: AiModelPriceState | null;
	/** Null when the change deleted the price. */
	readonly newState: AiModelPriceState | null;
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
