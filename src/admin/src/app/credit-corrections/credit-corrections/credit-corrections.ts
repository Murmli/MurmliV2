import { HttpErrorResponse, httpResource } from "@angular/common/http";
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
import { CONFIGURATION } from "../../configuration";
import { Session } from "../../session/session";
import { replaceLostFocus } from "../../shared/lost-focus";
import type { AccountSearchResult } from "../account";
import { AccountCredits } from "../account-credits/account-credits";
import { AccountSummary } from "../account-summary/account-summary";

// Term and chosen account stay out of the address, the browser would keep them in its history
@Component({
	imports: [AccountCredits, AccountSummary, FormField, FormRoot],
	selector: "app-credit-corrections",
	templateUrl: "./credit-corrections.html",
})
export class CreditCorrections {
	private readonly session = inject(Session);
	private readonly searchUrl =
		`${inject(CONFIGURATION).apiOrigin}/v1/admin/accounts/search`;
	// An object, so searching for the same term again asks the server again
	private readonly search = signal<{ readonly term: string } | undefined>(
		undefined,
	);
	protected readonly result = httpResource<AccountSearchResult>(() => {
		const body = this.search();
		return body && { url: this.searchUrl, method: "POST", body };
	});
	private readonly entry = signal("");
	private readonly isEntryRefused = linkedSignal({
		source: this.entry,
		computation: () => false,
	});
	protected readonly isRefused = computed(() => {
		const error = this.result.error();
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
				action: async () => this.search.set({ term: this.entry().trim() }),
				onInvalid: () => {
					this.isEntryRefused.set(true);
					this.searchForm().focusBoundControl();
				},
			},
		},
	);
	protected readonly accountId = signal<string | null>(null);
	private readonly injector = inject(Injector);
	private readonly termField = viewChild<ElementRef<HTMLElement>>("termField");

	protected chooseOwnAccount(): void {
		const state = this.session.state();
		if (state.status === "signed-in") {
			this.accountId.set(state.accountId);
		}
	}

	protected close(): void {
		this.accountId.set(null);
		// The balances may have changed
		this.result.reload();
		replaceLostFocus(this.injector, this.termField);
	}
}
