import {
	type AiModelPriceState,
	maximumDecimals,
} from "../shared/ai-model-price-text";

/** What a person enters. */
export interface AiModelPriceDraft {
	readonly model: string;
	readonly validFrom: string;
	readonly input: string;
	readonly output: string;
}

type AmountError = "unreadable" | "negative" | "ambiguous" | "too-precise";

/** The number whose JSON has exactly the entered digits, or why the entry is no amount. */
export function readAmount(entry: string): number | AmountError {
	const text = entry.trim();
	if (/^-\d/.test(text)) {
		return "negative";
	}
	// 1.234 means 1234 to a German reader and little more than 1 to an English one.
	// 1.234,5 is clear, but only this reason names the dot that has to go.
	if (/^[1-9]\d{0,2}(?:\.\d{3})+(?:,\d*)?$/.test(text)) {
		return "ambiguous";
	}
	const match = /^\d+(?:[.,](\d*))?$/.exec(text);
	if (match === null) {
		return "unreadable";
	}
	const [, decimals = ""] = match;
	return decimals.length > maximumDecimals
		? "too-precise"
		: Number(text.replace(",", "."));
}

/** False also outside the years 2000 to 2999: a date input turns the entry 26 into the year 26. */
export function isDay(entry: string): boolean {
	return /^2\d{3}-\d{2}-\d{2}$/.test(entry);
}

export function createDraft(
	model: string,
	state?: AiModelPriceState,
): AiModelPriceDraft {
	return {
		model,
		validFrom: state?.validFrom ?? "",
		input: formatAmount(state?.inputPerMillionTokens),
		output: formatAmount(state?.outputPerMillionTokens),
	};
}

/** Null as long as the entry is no price. */
export function readDraft({
	validFrom,
	input,
	output,
}: AiModelPriceDraft): AiModelPriceState | null {
	const inputPerMillionTokens = readAmount(input);
	const outputPerMillionTokens = readAmount(output);
	return isDay(validFrom) &&
		typeof inputPerMillionTokens === "number" &&
		typeof outputPerMillionTokens === "number"
		? { validFrom, inputPerMillionTokens, outputPerMillionTokens }
		: null;
}

function formatAmount(amount?: number): string {
	return amount?.toString().replace(".", ",") ?? "";
}
