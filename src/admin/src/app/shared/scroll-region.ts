import { Directive, input } from "@angular/core";

/** For content wider than a phone. Safari does not let the keyboard reach a scrollable area by itself. */
@Directive({
	host: {
		"[attr.aria-label]": "label()",
		class:
			"overflow-x-auto focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary-text",
		role: "region",
		tabindex: "0",
	},
	selector: "[appScrollRegion]",
})
export class ScrollRegion {
	readonly label = input.required<string>({ alias: "appScrollRegion" });
}
