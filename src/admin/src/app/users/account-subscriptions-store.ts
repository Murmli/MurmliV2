import { DestroyRef, inject } from "@angular/core";
import {
	patchState,
	signalStore,
	withHooks,
	withMethods,
	withState,
} from "@ngrx/signals";
import { hasProblemType } from "../shared/problem-type";
import type {
	AccountSubscriptions,
	RefreshedAccountSubscriptions,
	Subscription,
} from "./account";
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
			destroyRef = inject(DestroyRef),
		) => {
			function show(
				{ account, subscriptions }: AccountSubscriptions,
				status: AccountSubscriptionsState["status"],
			): void {
				accountStore.change(account, destroyRef);
				patchState(store, { subscriptions, status });
			}

			return {
				/** Never fails, the outcome is in the signals. */
				async load(): Promise<void> {
					patchState(store, { status: "loading" });
					try {
						show(
							await accountStore.post<AccountSubscriptions>("subscriptions"),
							"loaded",
						);
					} catch {
						patchState(store, { status: "not-loaded" });
					}
				},
				/** Never fails, the outcome is in the signals. Makes the API ask RevenueCat, a repetition books nothing twice. */
				async refresh(): Promise<void> {
					if (store.status() === "refreshing") {
						return;
					}
					patchState(store, { status: "refreshing" });
					try {
						const answer =
							await accountStore.post<RefreshedAccountSubscriptions>(
								"subscription-refreshes",
							);
						show(answer, answer.subscriptionChanged ? "changed" : "unchanged");
					} catch (error) {
						patchState(store, {
							status: hasProblemType(error, "store-unavailable")
								? "unavailable"
								: "not-refreshed",
						});
					}
				},
			};
		},
	),
	withHooks({ onInit: ({ load }) => void load() }),
);
