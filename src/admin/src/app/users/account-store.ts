import { HttpClient } from "@angular/common/http";
import { type DestroyRef, inject } from "@angular/core";
import {
	patchState,
	signalStore,
	withComputed,
	withMethods,
	withState,
} from "@ngrx/signals";
import { firstValueFrom } from "rxjs";
import { CONFIGURATION } from "../configuration";
import { Session } from "../session/session";
import type { Account, AccountSearchResult } from "./account";
import { isAccountMissing } from "./account-missing";

interface AccountState {
	/** As in the last answer that a page got while it was open. */
	readonly account: Account | null;
	/** Deleted, its deletion has begun, or there never was one. */
	readonly isMissing: boolean;
	readonly hasFailed: boolean;
}

// Provided for each account that is opened. The pages below take the id from here, a matrix parameter in their address would replace it there
export const AccountStore = signalStore(
	withState<AccountState>({
		account: null,
		isMissing: false,
		hasFailed: false,
	}),
	withComputed(({ account }, { state } = inject(Session)) => ({
		isOwnAccount: () => {
			const session = state();
			return (
				session.status === "signed-in" &&
				session.accountId === account()?.accountId
			);
		},
	})),
	withMethods(
		(
			store,
			http = inject(HttpClient),
			url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/accounts`,
		) => ({
			/** Never fails, the outcome is in the signals. */
			async load(accountId: string): Promise<void> {
				patchState(store, { hasFailed: false });
				try {
					const {
						accounts: [account],
					} = await firstValueFrom(
						http.post<AccountSearchResult>(`${url}/search`, {
							term: accountId,
						}),
					);
					patchState(store, account ? { account } : { isMissing: true });
				} catch {
					patchState(store, { hasFailed: true });
				}
			},
			/** About this account. Fails like the call itself, but notes here first if the account is gone. */
			async post<Answer>(
				path: string,
				body?: object,
				headers?: Record<string, string>,
			): Promise<Answer> {
				try {
					return await firstValueFrom(
						http.post<Answer>(
							`${url}/${path}`,
							{ accountId: store.account()?.accountId, ...body },
							{ headers },
						),
					);
				} catch (error) {
					if (isAccountMissing(error)) {
						patchState(store, { isMissing: true });
					}
					throw error;
				}
			},
			/** Only while the page that learned them is open: the account outlives it, and a page opened since may already show a newer state. */
			change(changes: Partial<Account>, page: DestroyRef): void {
				if (!page.destroyed) {
					patchState(store, ({ account }) => ({
						account: account && { ...account, ...changes },
					}));
				}
			},
			markMissing: () => patchState(store, { isMissing: true }),
		}),
	),
);
