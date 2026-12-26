import { Dialog } from "@angular/cdk/dialog";
import {
	Component,
	DestroyRef,
	inject,
	input,
	TemplateRef,
	ViewContainerRef,
	viewChild,
} from "@angular/core";
import { firstValueFrom } from "rxjs";

let dialogCount = 0;

@Component({
	selector: "app-confirm-dialog",
	templateUrl: "./confirm-dialog.html",
})
export class ConfirmDialog {
	readonly heading = input.required<string>();
	readonly confirmLabel = input.required<string>();
	protected readonly id = `confirm-dialog-${dialogCount++}`;
	private readonly template = viewChild.required(TemplateRef);
	private readonly dialog = inject(Dialog);
	private readonly viewContainerRef = inject(ViewContainerRef);
	private readonly destroyRef = inject(DestroyRef);

	/** False when the person cancels, also with Escape, when this component is destroyed, or without opening when any dialog is open. */
	async confirm(): Promise<boolean> {
		if (
			// A page may finish checking an entry after the person has left it, the CDK would then open a broken dialog
			this.destroyRef.destroyed ||
			// Holding Enter could open several, and closing one would free the page behind the others
			this.dialog.openDialogs.length > 0
		) {
			return false;
		}
		const dialogRef = this.dialog.open<boolean>(this.template(), {
			// Closes the dialog with this component, such as when the session ends
			viewContainerRef: this.viewContainerRef,
			ariaModal: true,
			ariaLabelledBy: `${this.id}-heading`,
			ariaDescribedBy: `${this.id}-content`,
			// Focus on the first button would open a long content scrolled to its end
			autoFocus: "first-heading",
			// The second click of a double click on the opening button hits the backdrop. Escape is handled below
			disableClose: true,
			// Before the CDK returns the focus, an inert page would refuse it
			closePredicate: () => {
				setPageInert(false);
				return true;
			},
			disableAnimations: true,
			backdropClass: "bg-black/60",
			// Not as classes: max-width and max-height of the CDK are in no cascade layer and override Tailwind
			width: "calc(100% - 2rem)",
			maxWidth: "32rem",
			maxHeight: "calc(100dvh - 2rem)",
		});
		// The CDK only hides the page behind from screen readers, the keyboard would still reach it
		setPageInert(true);
		// With this component the CDK closes the dialog only after App has moved the focus
		const unregister = this.destroyRef.onDestroy(() => setPageInert(false));
		// Otherwise a press on the backdrop takes the focus, and its return scrolls the content to the top
		dialogRef.overlayRef.backdropElement?.addEventListener(
			"mousedown",
			(event) => event.preventDefault(),
		);
		dialogRef.keydownEvents.subscribe((event) => {
			if (event.key === "Escape") {
				event.preventDefault();
				dialogRef.close();
			}
		});
		const isConfirmed = await firstValueFrom(dialogRef.closed);
		unregister();
		return isConfirmed ?? false;
	}
}

function setPageInert(isInert: boolean): void {
	document.querySelector("app-root")?.toggleAttribute("inert", isInert);
}
