import { HttpErrorResponse } from "@angular/common/http";
import {
	Component,
	computed,
	inject,
	linkedSignal,
	signal,
} from "@angular/core";
import { FormField, FormRoot, form, validate } from "@angular/forms/signals";
import { Router, RouterLink } from "@angular/router";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { HlmLabelImports } from "@spartan-ng/helm/label";
import { HlmTableImports } from "@spartan-ng/helm/table";
import { Session } from "../../session/session";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { isAccountId } from "../account-id";
import { AccountList } from "../account-list/account-list";
import { AccountListsStore } from "../account-lists-store";
import { AccountSearchStore } from "../account-search-store";
import { describeAmount, describeDay } from "../credit-correction-value";

@Component({
	imports: [
		AccountList,
		FormField,
		FormRoot,
		HlmButtonImports,
		HlmCardImports,
		HlmLabelImports,
		HlmTableImports,
		Message,
		ProgressMessage,
		RouterLink,
	],
	providers: [AccountListsStore],
	selector: "app-account-search",
	templateUrl: "./account-search.html",
})
export class AccountSearch {
	protected readonly store = inject(AccountSearchStore);
	protected readonly lists = inject(AccountListsStore);
	protected readonly describeAmount = describeAmount;
	protected readonly describeDay = describeDay;
	private readonly router = inject(Router);
	private readonly session = inject(Session);
	protected readonly ownAccountLink = computed(() => {
		const state = this.session.state();
		return state.status === "signed-in" ? ["/user", state.accountId] : null;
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
				action: async () => {
					const term = this.entry().trim();
					if (isAccountId(term)) {
						await this.router.navigate(["/user", term]);
					} else {
						this.store.search(term);
					}
				},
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
