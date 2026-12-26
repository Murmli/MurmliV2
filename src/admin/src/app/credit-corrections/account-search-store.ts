import { httpResource } from "@angular/common/http";
import { inject } from "@angular/core";
import {
	patchState,
	signalStore,
	withComputed,
	withMethods,
	withProps,
	withState,
} from "@ngrx/signals";
import { CONFIGURATION } from "../configuration";
import type { AccountSearchResult } from "./account";

interface AccountSearchState {
	/** An object, so searching for the same term again asks the server again. */
	readonly _search: { readonly term: string } | null;
}

// The term stays out of the address, it can be a display name and the browser would keep it in its history
export const AccountSearchStore = signalStore(
	withState<AccountSearchState>({ _search: null }),
	withProps(({ _search }) => {
		const url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/accounts/search`;
		const result = httpResource<AccountSearchResult>(() => {
			const body = _search();
			return body ? { url, method: "POST", body } : undefined;
		});
		return { _result: result, result: result.asReadonly() };
	}),
	withComputed(({ _search }) => ({ term: () => _search()?.term ?? "" })),
	withMethods((store) => ({
		search: (term: string) => patchState(store, { _search: { term } }),
		reload: () => store._result.reload(),
	})),
);
