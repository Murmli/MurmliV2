import { Component, input } from "@angular/core";
import { type FieldTree, FormField } from "@angular/forms/signals";
import { HlmLabelImports } from "@spartan-ng/helm/label";
import { Message } from "../message/message";
import { maximumReasonLength } from "../reason";

/** The field for the reason of a change, with `validateReason` in the schema of its form. */
@Component({
	host: { class: "flex flex-col gap-2" },
	imports: [FormField, HlmLabelImports, Message],
	selector: "app-reason-field",
	templateUrl: "./reason-field.html",
})
export class ReasonField {
	readonly field = input.required<FieldTree<string>>();
	/** Who can see the reason. */
	readonly hint = input.required<string>();
	/** Whether the person has tried to submit the form, a field left empty has no error before. */
	readonly isRefused = input.required<boolean>();
	protected readonly maximumReasonLength = maximumReasonLength;
}
