import type { CreditCorrection } from "./account";

/** What a person enters. */
export interface CreditCorrectionDraft {
	readonly direction: "" | "credit" | "deduction";
	readonly amount: string;
	readonly reason: string;
}

// The API refuses anything beyond these
export const maximumAmount = 1_000_000;
export const maximumReasonLength = 200;

export const emptyDraft: CreditCorrectionDraft = {
	direction: "",
	amount: "",
	reason: "",
};

const amountFormat = new Intl.NumberFormat("de-DE");
const signedAmountFormat = new Intl.NumberFormat("de-DE", {
	signDisplay: "exceptZero",
});
const dayFormat = new Intl.DateTimeFormat("de-DE", {
	day: "2-digit",
	month: "2-digit",
	year: "numeric",
	timeZone: "Europe/Berlin",
});

/** Null for anything but a whole number from 1 to the maximum. */
export function readAmount(entry: string): number | null {
	const text = entry.trim();
	// Also as the page shows it, 1.000 must never become 1
	if (!/^(?:\d+|[1-9]\d{0,2}(?:\.\d{3})+)$/.test(text)) {
		return null;
	}
	const amount = Number(text.replaceAll(".", ""));
	return amount >= 1 && amount <= maximumAmount ? amount : null;
}

/** Null as long as the entry is no correction. */
export function readDraft({
	direction,
	amount: amountEntry,
	reason: reasonEntry,
}: CreditCorrectionDraft): CreditCorrection | null {
	const amount = readAmount(amountEntry);
	const reason = reasonEntry.trim();
	return direction === "" ||
		amount === null ||
		reason === "" ||
		reason.length > maximumReasonLength
		? null
		: { amount: direction === "credit" ? amount : -amount, reason };
}

export function describeAmount(amount: number): string {
	return amountFormat.format(amount);
}

export function describeSignedAmount(amount: number): string {
	return signedAmountFormat.format(amount);
}

/** The German day, wherever the browser is. */
export function describeDay(timestamp: number): string {
	return dayFormat.format(timestamp);
}
