import { describeAction } from "../shared/ai-action-text";
import type { CreditBooking } from "./account";

const kinds = new Map([
	["startingCredits", "Startguthaben"],
	["quota", "Kontingent"],
	["debit", "Abbuchung"],
	["reversal", "Rückbuchung"],
	["expiry", "Verfall"],
	["correction", "Korrektur"],
]);

const causes = new Map([
	["date", "Verfallsdatum erreicht"],
	["subscription", "Im Zusammenhang mit einem Abo oder einer Abo-Teilung"],
	["storeRefund", "Erstattung durch den Store"],
]);

/** The key itself for a kind this page does not know yet. */
export function describeKind(kind: string): string {
	return kinds.get(kind) ?? kind;
}

/** Why it expired or which action was ordered, null where the kind says it all. */
export function describeOccasion({
	cause,
	actionKind,
}: CreditBooking): string | null {
	if (cause !== null) {
		return causes.get(cause) ?? cause;
	}
	return actionKind && describeAction(actionKind);
}
