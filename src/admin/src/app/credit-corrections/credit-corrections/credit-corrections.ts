import { HttpErrorResponse } from "@angular/common/http";
import {
	Component,
	computed,
	type ElementRef,
	Injector,
	inject,
	linkedSignal,
	signal,
	viewChild,
} from "@angular/core";
import { FormField, FormRoot, form, validate } from "@angular/forms/signals";
import { replaceLostFocus } from "../../shared/lost-focus";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { AccountCredits } from "../account-credits/account-credits";
import { AccountSummary } from "../account-summary/account-summary";
import { CreditCorrectionsStore } from "../credit-corrections-store";

@Component({
	imports: [
		AccountCredits,
		AccountSummary,
		FormField,
		FormRoot,
		ProgressMessage,
	],
	providers: [CreditCorrectionsStore],
	selector: "app-credit-corrections",
	templateUrl: "./credit-corrections.html",
})
export class CreditCorrections {
	protected readonly store = inject(CreditCorrectionsStore);
	private readonly entry = signal("");
	private readonly isEntryRefused = linkedSignal({
		source: this.entry,
		computation: () => false,
	});
	protected readonly isRefused = computed(() => {
		const error = this.store.result.error();
		return (
			this.isEntryRefused() ||
			(error instanceof HttpErrorResponse && error.status === 400)
		);
	});
	protected readonly searchForm = form(
		this.entry,
		(path) =>
			validate(path, ({ value }) =>
				value().trim() === "" ? { kind: "missing" } : undefined,
			),
		{
			submission: {
				action: async () => this.store.search(this.entry().trim()),
				onInvalid: () => {
					this.isEntryRefused.set(true);
					this.searchForm().focusBoundControl();
				},
			},
		},
	);
	private readonly injector = inject(Injector);
	private readonly termField = viewChild<ElementRef<HTMLElement>>("termField");

	protected close(): void {
		this.store.close();
		replaceLostFocus(this.injector, this.termField);
	}
}
