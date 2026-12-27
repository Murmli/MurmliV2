const texts = new Map([
	["refineShoppingListItem", "Bereinigen eines rohen Eintrags"],
]);

/** The key itself for an action this page does not know yet. */
export function describeAction(key: string): string {
	return texts.get(key) ?? key;
}
