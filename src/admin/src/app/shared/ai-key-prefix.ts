/** Whether somebody has pasted a key into a text that everybody sees. */
export function containsAiKey(text: string): boolean {
	return /sk-ant-/i.test(text);
}
