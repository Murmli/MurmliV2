const texts = new Map([["anthropic", "Anthropic"]]);

/** The providers this page knows, the preselected one first. */
export const aiProviders: readonly string[] = [...texts.keys()];

/** The key itself for a provider this page does not know yet. */
export function describeProvider(key: string): string {
	return texts.get(key) ?? key;
}
