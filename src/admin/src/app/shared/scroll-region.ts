import { Directive, input } from "@angular/core";

/**
 * For content wider than a phone. Safari does not let the keyboard reach a scrollable area by itself.
 * The outline of the focus lies inside, a card would cut it off.
 */
@Directive({
	host: {
		"[attr.aria-label]": "label()",
		class: "overflow-x-auto focus-outline focus-visible:-outline-offset-2",
		role: "region",
		tabindex: "0",
	},
	selector: "[appScrollRegion]",
})
export class ScrollRegion {
	readonly label = input.required<string>({ alias: "appScrollRegion" });
}
