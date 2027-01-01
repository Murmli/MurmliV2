import { HttpClient, httpResource } from "@angular/common/http";
import { inject } from "@angular/core";
import {
	patchState,
	signalStoreFeature,
	withMethods,
	withProps,
	withState,
} from "@ngrx/signals";
import { firstValueFrom } from "rxjs";
import { CONFIGURATION } from "../configuration";
import { sequential } from "./sequential";

/** A list that the store loads again after each change, and the person if that failed. */
export function withRefreshableList<List>(path: string) {
	return signalStoreFeature(
		withState({
			/** The list could not be loaded again although it may have changed. */
			isOutdated: false,
			/** Only while the person waits for it. */
			isRefreshing: false,
		}),
		withProps(() => {
			const url = `${inject(CONFIGURATION).apiOrigin}${path}`;
			const list = httpResource<List>(() => url);
			return { _url: url, _list: list, list: list.asReadonly() };
		}),
		withMethods((store, http = inject(HttpClient)) => ({
			reload: () => store._list.reload(),
			/** False if that failed, the previous list then stays. */
			_refresh: sequential(async () => {
				try {
					store._list.set(await firstValueFrom(http.get<List>(store._url)));
					patchState(store, { isOutdated: false });
					return true;
				} catch {
					patchState(store, { isOutdated: true });
					return false;
				}
			}),
		})),
		withMethods((store) => ({
			async refresh(): Promise<void> {
				if (!store.isRefreshing()) {
					patchState(store, { isRefreshing: true });
					await store._refresh();
					patchState(store, { isRefreshing: false });
				}
			},
			/** For an entry that changes nothing. The page can be older than the database. */
			async _checkUnchanged(holds: () => boolean) {
				if (!(await store._refresh())) {
					return "not-loaded";
				}
				return holds() ? "unchanged" : "conflict";
			},
			/** Null for a failure that a later reload has resolved by showing the current state. */
			settle<Status extends string>(status: Status) {
				if (store.isOutdated()) {
					return status;
				}
				if (status === "not-loaded" || status === "outcome-unknown") {
					return null;
				}
				return status === "conflict-not-loaded" ? "conflict" : status;
			},
		})),
	);
}
