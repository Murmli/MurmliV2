import { httpResource } from "@angular/common/http";
import { inject } from "@angular/core";
import { signalStore, withMethods, withProps } from "@ngrx/signals";
import { CONFIGURATION } from "../configuration";
import type { ListedAccounts } from "./account";

// Provided by the search, so every visit loads the lists anew: the page of an account may have changed them
export const AccountListsStore = signalStore(
	withProps(() => {
		const url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/accounts`;
		const admins = httpResource<ListedAccounts>(() => `${url}/admins`);
		return { _admins: admins, admins: admins.asReadonly() };
	}),
	withMethods(({ _admins }) => ({
		reloadAdmins: () => _admins.reload(),
	})),
);
