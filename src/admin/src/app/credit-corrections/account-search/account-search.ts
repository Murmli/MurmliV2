import { HttpErrorResponse } from "@angular/common/http";
import {
	Component,
	computed,
	inject,
	linkedSignal,
	signal,
} from "@angular/core";
import { FormField, FormRoot, form, validate } from "@angular/forms/signals";
import { RouterLink } from "@angular/router";
import { Session } from "../../session/session";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { AccountSearchStore } from "../account-search-store";
import { AccountSummary } from "../account-summary/account-summary";

@Component({
	imports: [AccountSummary, FormField, FormRoot, ProgressMessage, RouterLink],
	selector: "app-account-search",
	templateUrl: "./account-search.html",
})
export class AccountSearch {
	protected readonly store = inject(AccountSearchStore);
	private readonly session = inject(Session);
	protected readonly ownAccountLink = computed(() => {
		const state = this.session.state();
		return state.status === "signed-in" ? ["/credits", state.accountId] : null;
	});
	private readonly entry = signal(this.store.term());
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

	constructor() {
		// The balances may have changed on the page of an account
		this.store.reload();
	}
}
