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
		const locked = httpResource<ListedAccounts>(() => `${url}/locked`);
		return {
			_admins: admins,
			_aiLocked: aiLocked,
			_locked: locked,
			admins: admins.asReadonly(),
			aiLocked: aiLocked.asReadonly(),
			locked: locked.asReadonly(),
		};
	}),
	withMethods(({ _admins, _aiLocked, _locked }) => ({
		reloadAdmins: () => _admins.reload(),
		reloadAiLocked: () => _aiLocked.reload(),
		reloadLocked: () => _locked.reload(),
	})),
);
