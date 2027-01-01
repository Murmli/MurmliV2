import { HttpClient } from "@angular/common/http";
import { DestroyRef, inject } from "@angular/core";
import {
	patchState,
	signalStore,
	withHooks,
	withMethods,
	withState,
} from "@ngrx/signals";
import { firstValueFrom } from "rxjs";
import { CONFIGURATION } from "../configuration";
import { hasProblemType } from "../shared/problem-type";
import type {
	AccountSubscriptions,
	RefreshedAccountSubscriptions,
	Subscription,
} from "./account";
import { isAccountMissing } from "./account-missing";
import { AccountStore } from "./account-store";

interface AccountSubscriptionsState {
	/** As stored by the API, null until they are loaded. */
	readonly subscriptions: readonly Subscription[] | null;
	readonly status:
		| "loading"
		| "loaded"
		| "not-loaded"
		| "refreshing"
		| "changed"
		| "unchanged"
		/** RevenueCat did not answer, nothing was stored. */
		| "unavailable"
		/** What RevenueCat answered may be stored or not. */
		| "not-refreshed";
}

// Provided by the page, so a late answer never reaches the next account
export const AccountSubscriptionsStore = signalStore(
	withState<AccountSubscriptionsState>({
		subscriptions: null,
		status: "loading",
	}),
	withMethods(
		(
			store,
			accountStore = inject(AccountStore),
			http = inject(HttpClient),
			url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/accounts`,
			destroyRef = inject(DestroyRef),
		) => {
			const request = <Answer>(path: string) =>
				firstValueFrom(
					http.post<Answer>(`${url}/${path}`, {
						accountId: accountStore.account()?.accountId,
					}),
				);

			function show(
				{ account, subscriptions }: AccountSubscriptions,
				status: AccountSubscriptionsState["status"],
			): void {
				accountStore.change(account, destroyRef);
				patchState(store, { subscriptions, status });
			}

			function fail(
				error: unknown,
				status: AccountSubscriptionsState["status"],
			): void {
				if (isAccountMissing(error)) {
					accountStore.markMissing();
				}
				patchState(store, { status });
			}

			return {
				/** Never fails, the outcome is in the signals. */
				async load(): Promise<void> {
					patchState(store, { status: "loading" });
					try {
						show(
							await request<AccountSubscriptions>("subscriptions"),
							"loaded",
						);
					} catch (error) {
						fail(error, "not-loaded");
					}
				},
				/** Never fails, the outcome is in the signals. Makes the API ask RevenueCat, a repetition books nothing twice. */
				async refresh(): Promise<void> {
					if (store.status() === "refreshing") {
						return;
					}
					patchState(store, { status: "refreshing" });
					try {
						const answer = await request<RefreshedAccountSubscriptions>(
							"subscription-refreshes",
						);
						show(answer, answer.subscriptionChanged ? "changed" : "unchanged");
					} catch (error) {
						fail(
							error,
							hasProblemType(error, "store-unavailable")
								? "unavailable"
								: "not-refreshed",
						);
					}
				},
			};
		},
	),
	withHooks({ onInit: ({ load }) => void load() }),
);
