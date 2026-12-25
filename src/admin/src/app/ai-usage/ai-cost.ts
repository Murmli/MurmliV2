const costFormat = new Intl.NumberFormat("de-DE", {
	style: "currency",
	currency: "USD",
	minimumFractionDigits: 2,
	maximumFractionDigits: 4,
});
const lowestShownCost = 0.0001;

/** The cost is null where no answer has a price, which must never look like 0. */
export function describeCost(cost: number | null, isComplete: boolean): string {
	if (cost === null) {
		return "Preis fehlt";
	}
	const text =
		cost > 0 && cost < lowestShownCost
			? `unter ${costFormat.format(lowestShownCost)}`
			: costFormat.format(cost);
	return isComplete ? text : `${text} (unvollständig)`;
}
