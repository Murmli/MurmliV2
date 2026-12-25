import { afterNextRender, type ElementRef, type Injector } from "@angular/core";

/** Once the focused element is gone. Anywhere else the person has put the focus there. */
export function replaceLostFocus(
	injector: Injector,
	findReplacement: () => ElementRef<HTMLElement> | undefined,
): void {
	afterNextRender(
		() => {
			if (document.activeElement === document.body) {
				findReplacement()?.nativeElement.focus();
			}
		},
		{ injector },
	);
}
