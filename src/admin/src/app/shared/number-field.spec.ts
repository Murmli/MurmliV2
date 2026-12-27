import { inputBinding } from "@angular/core";
import { TestBed } from "@angular/core/testing";
import { accepts } from "../../testing/page";
import { NumberField } from "./number-field";

describe("NumberField", () => {
	function createField(kind: "whole" | "decimal"): Element {
		const field = TestBed.createDirective(NumberField, {
			bindings: [inputBinding("appNumberField", () => kind)],
			tagName: "input",
		});
		field.detectChanges();
		return field.nativeElement;
	}

	it.each([
		["whole", "0123456789"],
		["decimal", "0123456789,."],
	] as const)(
		"refuses every typed character that a %s number cannot contain",
		(kind, accepted) => {
			const field = createField(kind);

			expect(
				Array.from("0123456789,.-+e $")
					.filter((character) => accepts(field, character))
					.join(""),
			).toBe(accepted);
		},
	);

	it.each(["insertFromPaste", "insertFromDrop"])(
		"lets text through that it would refuse when typed: %s",
		(inputType) => {
			expect(accepts(createField("whole"), "1.5", inputType)).toBe(true);
		},
	);
});
