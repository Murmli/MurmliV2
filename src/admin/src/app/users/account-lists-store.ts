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
		const aiLocked = httpResource<ListedAccounts>(() => `${url}/ai-locked`);
		return {
			_admins: admins,
			_aiLocked: aiLocked,
			admins: admins.asReadonly(),
			aiLocked: aiLocked.asReadonly(),
		};
	}),
	withMethods(({ _admins, _aiLocked }) => ({
		reloadAdmins: () => _admins.reload(),
		reloadAiLocked: () => _aiLocked.reload(),
	})),
);
