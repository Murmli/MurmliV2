import { Directive, ElementRef, effect, inject, model } from "@angular/core";
import type { FormValueControl } from "@angular/forms/signals";

// Bound directly, Signal Forms keeps the day of a half-cleared date. Getting the same day back is
// then no change, so the input is not refilled and a message that ends with a change stays
@Directive({
	host: { "(input)": "value.set(input.value)" },
	selector: "input[appDateField]",
})
export class DateField implements FormValueControl<string> {
	readonly value = model("");
	protected readonly input: HTMLInputElement =
		inject<ElementRef<HTMLInputElement>>(ElementRef).nativeElement;

	constructor() {
		effect(() => {
			const value = this.value();
			// Writing the empty value of an incomplete date would clear its other parts
			if (this.input.value !== value) {
				this.input.value = value;
			}
		});
	}
}
