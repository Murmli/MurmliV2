import type { TestRequest } from "@angular/common/http/testing";

// Longer than a frame, in which Angular renders
export const settle = () => vi.advanceTimersByTimeAsync(20);

export async function answer(
	call: TestRequest,
	body: object | null,
): Promise<void> {
	call.flush(body);
	await settle();
}

export async function refuse(
	call: TestRequest,
	status: number,
	type?: string,
	details?: object,
): Promise<void> {
	call.flush(
		type ? { type: `tag:murmli.de,2026:${type}`, status, ...details } : null,
		{ status, statusText: "Refused" },
	);
	await settle();
}

export async function loseAnswer(call: TestRequest): Promise<void> {
	call.error(new ProgressEvent("error"));
	await settle();
}

/** The open confirmation. It is at the end of the body, not in the page that opened it. */
export const findDialog = () => document.querySelector("#confirm-dialog");

function findControl<Control extends HTMLElement>(
	selector: string,
	label: string,
): Control {
	const container = findDialog() ?? document;
	const control = Array.from(
		container.querySelectorAll<Control>(selector),
	).find(
		(candidate) =>
			(candidate.getAttribute("aria-label") ?? readText(candidate)) === label,
	);
	if (!control) {
		throw new Error(`There is no ${selector} ${label}`);
	}
	return control;
}

export const findButton = (label: string) =>
	findControl<HTMLButtonElement>("button", label);

export const findLink = (label: string) =>
	findControl<HTMLAnchorElement>("a", label);

/** A button or a link. */
export async function click(label: string): Promise<void> {
	findControl("a, button", label).click();
	await settle();
}

export const findInputs = (container: ParentNode = document) =>
	Array.from(container.querySelectorAll<HTMLInputElement>("form input"));

export function fill(input: HTMLInputElement, value: string): void {
	input.value = value;
	input.dispatchEvent(new Event("input"));
}

/** One value for each field of the open form, in their order. */
export async function enter(...values: string[]): Promise<void> {
	findInputs().forEach((input, index) => {
		fill(input, values[index]);
	});
	await settle();
}

export const readEntry = () => findInputs().map((input) => input.value);

/** Whether the field lets the text in, typed unless another input type is given. */
export const accepts = (
	field: Element,
	data: string,
	inputType = "insertText",
) =>
	field.dispatchEvent(
		new InputEvent("beforeinput", { cancelable: true, data, inputType }),
	);

export const readText = (element: Element) =>
	element.textContent?.replaceAll(/\s+/g, " ").trim();

export const readTexts = (selector: string, container: ParentNode = document) =>
	Array.from(container.querySelectorAll(selector), readText);

export const readAlerts = () => readTexts("[role=alert]");

export function readDialog() {
	const dialog = findDialog();
	return dialog && readTexts("h2, p, dd", dialog);
}

/** The entries of a history or of any other list of changes. */
export const readHistory = (container: ParentNode = document) =>
	Array.from(container.querySelectorAll("li[appChangeEntry]"), (change) =>
		readTexts("p, dd", change),
	);
