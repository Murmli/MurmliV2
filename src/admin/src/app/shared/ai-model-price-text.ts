/** Both amounts in US dollars. */
export interface AiModelPriceState {
	/** The first German day as yyyy-MM-dd. */
	readonly validFrom: string;
	readonly inputPerMillionTokens: number;
	readonly outputPerMillionTokens: number;
}

export interface PriceChange {
	/** Null when the change created the price. */
	readonly oldState: AiModelPriceState | null;
	/** Null when the change deleted the price. */
	readonly newState: AiModelPriceState | null;
}

export const maximumDecimals = 6;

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

export function describeAmount(amount: number): string {
	return amountFormat.format(amount);
}

export function describeState(state: AiModelPriceState | null): string {
	return state === null
		? "kein Preis"
		: `ab ${dayFormat.format(Date.parse(state.validFrom))}: Input ${describeAmount(state.inputPerMillionTokens)}, Output ${describeAmount(state.outputPerMillionTokens)} je Million Tokens`;
}

export function describePriceChange({
	oldState,
	newState,
}: PriceChange): string {
	if (oldState === null) {
		return "Angelegt";
	}
	return newState === null ? "Gelöscht" : "Korrigiert";
}
