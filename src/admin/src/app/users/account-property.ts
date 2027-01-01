import { HttpClient } from "@angular/common/http";
import { DestroyRef, inject } from "@angular/core";
import {
	patchState,
	signalStoreFeature,
	withHooks,
	withMethods,
	withState,
} from "@ngrx/signals";
import { firstValueFrom, tap } from "rxjs";
import { CONFIGURATION } from "../configuration";
import { hasProblemType } from "../shared/problem-type";
import { sequential } from "../shared/sequential";
import { storeChange } from "../shared/stored-change";
import type { Account } from "./account";
import { isAccountMissing } from "./account-missing";
import { AccountStore } from "./account-store";

export interface AccountProperty<Details> {
	/** Of the read below `/v1/admin/accounts`. A change goes to the same path with `-changes` and answers alike. */
	readonly path: string;
	readonly conflictTypes: readonly string[];
	/** For a property that the other pages of the account show as well. */
	readonly readAccount?: (details: Details) => Partial<Account>;
}

interface AccountPropertyState<Details> {
	readonly details: Details | null;
	readonly isLoading: boolean;
	/** What is shown may be old. No change may start from it: naming only the wanted state, it would undo one made in between. */
	readonly hasFailed: boolean;
}

/** Something about an account that a person switches on and off, such as its role, with its history. */
export function withAccountProperty<Details>({
	path,
	conflictTypes,
	readAccount,
}: AccountProperty<Details>) {
	return signalStoreFeature(
		withState<AccountPropertyState<Details>>({
			details: null,
			isLoading: false,
			hasFailed: false,
		}),
		withMethods(
			(
				store,
				accountStore = inject(AccountStore),
				http = inject(HttpClient),
				url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/accounts`,
				destroyRef = inject(DestroyRef),
			) => {
				const send = (endpoint: string, change?: object) =>
					http
						.post<Details>(`${url}/${endpoint}`, {
							accountId: accountStore.account()?.accountId,
							...change,
						})
						.pipe(
							tap({
								next: (details) => {
									if (readAccount) {
										accountStore.change(readAccount(details), destroyRef);
									}
								},
								error: (error) => {
									// The answer with the role does not tell it
									if (hasProblemType(error, "account-is-locked")) {
										accountStore.change({ isLocked: true }, destroyRef);
									}
								},
							}),
						);

				const refresh = sequential(async () => {
					patchState(store, { isLoading: true });
					try {
						const details = await firstValueFrom(send(path));
						patchState(store, { details, isLoading: false, hasFailed: false });
						return true;
					} catch (error) {
						if (isAccountMissing(error)) {
							accountStore.markMissing();
						}
						patchState(store, { isLoading: false, hasFailed: true });
						return false;
					}
				});

				return {
					/** Never fails, the outcome is in the signals. */
					async load(): Promise<void> {
						if (!store.isLoading()) {
							await refresh();
						}
					},
					async _change(
						change: object,
						isStored: (details: Details) => boolean,
					) {
						const outcome = await storeChange({
							request: send(`${path}-changes`, change),
							conflictTypes,
							refresh,
							isStored: () => {
								const details = store.details();
								return details !== null && isStored(details);
							},
							// Not `account-gone` as well, that is the account of the person here
							readRefusal: (error) =>
								hasProblemType(error, "account-not-found") ? "missing" : null,
						});
						if (outcome === "missing") {
							accountStore.markMissing();
						}
						return outcome;
					},
				};
			},
		),
		withHooks({ onInit: ({ load }) => void load() }),
	);
}
