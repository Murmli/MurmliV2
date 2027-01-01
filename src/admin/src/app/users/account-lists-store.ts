import { httpResource } from "@angular/common/http";
import { inject } from "@angular/core";
import { signalStore, withProps } from "@ngrx/signals";
import { CONFIGURATION } from "../configuration";
import type { ListedAccounts } from "./account";

// Provided by the search, so every visit loads the lists anew: the page of an account may have changed them
export const AccountListsStore = signalStore(
	withProps(() => {
		const url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/accounts`;
		const loadList = (path: string) => {
			const result = httpResource<ListedAccounts>(() => `${url}/${path}`);
			return {
				result: result.asReadonly(),
				reload: () => result.reload(),
			};
		};
		return {
			admins: loadList("admins"),
			aiLocked: loadList("ai-locked"),
			locked: loadList("locked"),
		};
	}),
);
