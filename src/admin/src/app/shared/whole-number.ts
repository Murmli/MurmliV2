// Also as the page shows it, 1.000 must never become 1
export function readWholeNumber(text: string): bigint | null {
	const digits = text.trim();
	return /^(?:\d+|[1-9]\d{0,2}(?:\.\d{3})+)$/.test(digits)
		? BigInt(digits.replaceAll(".", ""))
		: null;
}
