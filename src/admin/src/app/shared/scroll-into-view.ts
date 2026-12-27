import { afterNextRender, ElementRef, inject } from "@angular/core";

/** For a message that can appear outside the visible area. */
export function scrollIntoViewOnceRendered(): void {
	const { nativeElement } = inject<ElementRef<HTMLElement>>(ElementRef);
	afterNextRender(() => nativeElement.scrollIntoView({ block: "nearest" }));
}
