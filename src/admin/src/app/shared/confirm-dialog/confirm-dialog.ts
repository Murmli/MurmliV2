import { Component, type ElementRef, input, viewChild } from "@angular/core";

let dialogCount = 0;

@Component({
	selector: "app-confirm-dialog",
	templateUrl: "./confirm-dialog.html",
})
export class ConfirmDialog {
	readonly heading = input.required<string>();
	readonly confirmLabel = input.required<string>();
	protected readonly id = `confirm-dialog-${dialogCount++}`;
	private readonly dialog =
		viewChild.required<ElementRef<HTMLDialogElement>>("dialog");

	/** False when the person cancels, also with Escape. The browser returns the focus. */
	confirm(): Promise<boolean> {
		const dialog = this.dialog().nativeElement;
		// Escape keeps the return value of the previous time
		dialog.returnValue = "";
		dialog.showModal();
		return new Promise((resolve) => {
			dialog.addEventListener(
				"close",
				() => resolve(dialog.returnValue === "confirmed"),
				{ once: true },
			);
		});
	}
}
