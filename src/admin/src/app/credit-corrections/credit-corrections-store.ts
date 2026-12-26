import { httpResource } from "@angular/common/http";
import { inject } from "@angular/core";
import {
	patchState,
	signalStore,
	withMethods,
	withProps,
	withState,
} from "@ngrx/signals";
import { CONFIGURATION } from "../configuration";
import { Session } from "../session/session";
import type { AccountSearchResult } from "./account";

interface CreditCorrectionsState {
	/** An object, so searching for the same term again asks the server again. */
	readonly _search: { readonly term: string } | null;
	readonly accountId: string | null;
}

// Term and chosen account stay out of the address, the browser would keep them in its history
export const CreditCorrectionsStore = signalStore(
	withState<CreditCorrectionsState>({ _search: null, accountId: null }),
	withProps(({ _search }) => {
		const url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/accounts/search`;
		const result = httpResource<AccountSearchResult>(() => {
			const body = _search();
			return body ? { url, method: "POST", body } : undefined;
		});
		return { _result: result, result: result.asReadonly() };
	}),
	withMethods((store, session = inject(Session)) => {
		const choose = (accountId: string) => patchState(store, { accountId });
		return {
			search: (term: string) => patchState(store, { _search: { term } }),
			reload: () => store._result.reload(),
			choose,
			chooseOwnAccount(): void {
				const state = session.state();
				if (state.status === "signed-in") {
					choose(state.accountId);
				}
			},
			close(): void {
				patchState(store, { accountId: null });
				// The balances may have changed
				store._result.reload();
			},
		};
	}),
);
