const statuses = new Map([
	["active", "Aktiv"],
	["trialing", "Testphase"],
	["in_grace_period", "Zahlungsaufschub des Stores"],
	["in_billing_retry", "Zahlung gescheitert, der Store versucht es weiter"],
	["paused", "Pausiert"],
	["expired", "Abgelaufen"],
	["incomplete", "Unvollständig"],
	["unknown", "Unbekannt"],
]);

const renewals = new Map([
	["will_renew", "Verlängert sich"],
	["will_not_renew", "Verlängert sich nicht"],
	["will_change_product", "Wechselt am Ende des Zeitraums das Produkt"],
	["will_pause", "Pausiert am Ende des Zeitraums"],
	[
		"requires_price_increase_consent",
		"Nur, wenn die Person dem höheren Preis zustimmt",
	],
	["has_already_renewed", "Schon für den nächsten Zeitraum verlängert"],
]);

/** The text of RevenueCat itself for a status this page does not know yet. */
export function describeStatus(status: string): string {
	return statuses.get(status) ?? status;
}

export function describeRenewal(renewal: string): string {
	return renewals.get(renewal) ?? renewal;
}
