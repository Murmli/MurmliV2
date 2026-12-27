import { Directive, input } from "@angular/core";

const refusedCharacters = { whole: /\D/, decimal: /[^\d,.]/ };

// Pasted and dropped text passes, it gets a message instead: Without the refused characters 1.5
// would become 15. The text of an input method cannot be cancelled anyway.
@Directive({
	host: {
		"(beforeinput)": "refuseTyped($event)",
		"[attr.inputmode]": "kind() === 'whole' ? 'numeric' : 'decimal'",
		autocomplete: "off",
	},
	selector: "input[appNumberField]",
})
export class NumberField {
	readonly kind = input.required<"whole" | "decimal">({
		alias: "appNumberField",
	});

	protected refuseTyped(event: InputEvent): void {
		if (
			event.inputType === "insertText" &&
			refusedCharacters[this.kind()].test(event.data ?? "")
		) {
			event.preventDefault();
		}
	}
}
