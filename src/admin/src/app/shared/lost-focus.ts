import {
	afterNextRender,
	type ElementRef,
	effect,
	Injector,
	inject,
	untracked,
} from "@angular/core";

/** Once the focused element is gone. Anywhere else the person has put the focus there. */
export function replaceLostFocus(
	injector: Injector,
	findReplacement: () => ElementRef<HTMLElement> | undefined,
): void {
	afterNextRender(
		{
			// Before the mixed phase, in which App moves a focus that is still lost to main
			write: () => {
				if (document.activeElement === document.body) {
					findReplacement()?.nativeElement.focus();
				}
			},
		},
		{ injector },
	);
}

/** Each time the condition ends, for an element that is only there while it holds. */
export function replaceLostFocusAfter(
	condition: () => boolean,
	findReplacement: () => ElementRef<HTMLElement> | undefined,
): void {
	const injector = inject(Injector);
	let previous = false;
	effect(() => {
		const current = condition();
		if (previous && !current) {
			untracked(() => replaceLostFocus(injector, findReplacement));
		}
		previous = current;
	});
}
