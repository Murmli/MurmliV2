import type {
	AiModelPrice,
	AiModelPriceChange,
	AiModelPriceState,
} from "./ai-model-price";

/** What a person enters. */
export interface AiModelPriceDraft {
	readonly model: string;
	readonly validFrom: string;
	readonly input: string;
	readonly output: string;
}

type AmountError = "unreadable" | "negative" | "ambiguous" | "too-precise";

const maximumDecimals = 6;

const amountFormat = new Intl.NumberFormat("de-DE", {
	style: "currency",
	currency: "USD",
	maximumFractionDigits: maximumDecimals,
});

const dayFormat = new Intl.DateTimeFormat("de-DE", {
	day: "2-digit",
	month: "2-digit",
	year: "numeric",
	timeZone: "UTC",
});

/** The number whose JSON has exactly the entered digits, or why the entry is no amount. */
export function readAmount(entry: string): number | AmountError {
	const text = entry.trim();
	if (/^-\d/.test(text)) {
		return "negative";
	}
	// 1.234 means 1234 to a German reader and little more than 1 to an English one.
	// 1.234,5 is clear, but only this reason names the dot that has to go.
	if (/^[1-9]\d{0,2}(?:\.\d{3})+(?:,\d+)?$/.test(text)) {
		return "ambiguous";
	}
	const match = /^\d+(?:[.,](\d+))?$/.exec(text);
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

export function describeAmount(amount: number): string {
	return amountFormat.format(amount);
}

export function describeState(state: AiModelPriceState | null): string {
	return state === null
		? "kein Preis"
		: `ab ${dayFormat.format(Date.parse(state.validFrom))}: Input ${describeAmount(state.inputPerMillionTokens)}, Output ${describeAmount(state.outputPerMillionTokens)} je Million Tokens`;
}

export function describeChange({
	oldState,
	newState,
}: AiModelPriceChange): string {
	if (oldState === null) {
		return "Angelegt";
	}
	return newState === null ? "Gelöscht" : "Korrigiert";
}

export function createDraft(price?: AiModelPrice): AiModelPriceDraft {
	return {
		model: price?.model ?? "",
		validFrom: price?.state.validFrom ?? "",
		input: formatAmount(price?.state.inputPerMillionTokens),
		output: formatAmount(price?.state.outputPerMillionTokens),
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
