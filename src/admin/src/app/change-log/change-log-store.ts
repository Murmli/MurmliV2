import { HttpClient, httpResource } from "@angular/common/http";
import { computed, inject } from "@angular/core";
import { toSignal } from "@angular/core/rxjs-interop";
import { ActivatedRoute, Router } from "@angular/router";
import {
	patchState,
	signalStore,
	withComputed,
	withLinkedState,
	withMethods,
	withProps,
	withState,
} from "@ngrx/signals";
import { firstValueFrom } from "rxjs";
import { CONFIGURATION } from "../configuration";
import type {
	ChangeLogPage,
	ListedAccount,
	LoggedChange,
} from "./logged-change";
import { areas } from "./logged-change-text";

interface OlderChanges {
	readonly entries: readonly LoggedChange[];
	readonly nextCursor: string | null;
	readonly status: "idle" | "loading" | "failed";
}

// Provided by the page, so every visit starts with the newest changes
export const ChangeLogStore = signalStore(
	// Not in the address like the area: the browser would keep the account id in its history
	withState<{ readonly personId: string | null }>({ personId: null }),
	withProps(() => {
		const route = inject(ActivatedRoute);
		const address = toSignal(route.queryParamMap, { requireSync: true });
		return {
			_route: route,
			_url: `${inject(CONFIGURATION).apiOrigin}/v1/admin/change-log`,
			/** Null also for one this page does not know, the API would refuse it. */
			area: computed(
				() =>
					areas.find(({ key }) => key === address().get("bereich"))?.key ??
					null,
			),
		};
	}),
	withComputed(({ area, personId }) => ({
		_filter: () => ({ area: area(), changedByAccountId: personId() }),
	})),
	withProps(({ _url, _filter }) => {
		const newest = httpResource<ChangeLogPage>(() => ({
			url: _url,
			method: "POST",
			body: { ..._filter(), cursor: null },
		}));
		return {
			_newest: newest,
			_newestPage: computed(() => (newest.hasValue() ? newest.value() : null)),
			_persons: httpResource<{ readonly accounts: readonly ListedAccount[] }>(
				() => `${_url}/authors`,
			),
		};
	}),
	// Starts anew with every other first page, so nothing of the previous filter remains
	withLinkedState(({ _newestPage }) => ({
		_older: (): OlderChanges => ({
			entries: [],
			nextCursor: _newestPage()?.nextCursor ?? null,
			status: "idle",
		}),
	})),
	withComputed(({ _newest, _newestPage, _older, _persons }) => ({
		/** The newest first. Null as long as there is no answer to the filter. */
		entries: () => {
			const page = _newestPage();
			return page && [...page.entries, ..._older.entries()];
		},
		isLoading: () => _newest.isLoading(),
		/** Also while they are loaded again. */
		hasFailed: () => _newest.error() !== undefined,
		hasOlder: () => _older().nextCursor !== null,
		olderStatus: () => _older().status,
		/** Everybody who has changed something. */
		persons: () => (_persons.hasValue() ? _persons.value().accounts : []),
		arePersonsLoading: () => _persons.isLoading(),
		/** Also while they are loaded again. */
		havePersonsFailed: () => _persons.error() !== undefined,
	})),
	withMethods((store, http = inject(HttpClient), router = inject(Router)) => ({
		reload: () => store._newest.reload(),
		reloadPersons: () => store._persons.reload(),
		showPerson: (personId: string | null) => patchState(store, { personId }),
		async showArea(area: string | null): Promise<void> {
			await router.navigate([], {
				relativeTo: store._route,
				queryParams: { bereich: area },
				scroll: "manual",
			});
		},
		async loadOlder(): Promise<void> {
			const newestPage = store._newestPage();
			const older = store._older();
			if (older.nextCursor === null || older.status === "loading") {
				return;
			}
			// A late answer must not appear below the changes of another filter
			const update = (_older: OlderChanges) => {
				if (store._newestPage() === newestPage) {
					patchState(store, { _older });
				}
			};
			update({ ...older, status: "loading" });
			try {
				const page = await firstValueFrom(
					http.post<ChangeLogPage>(store._url, {
						...store._filter(),
						cursor: older.nextCursor,
					}),
				);
				update({
					entries: [...older.entries, ...page.entries],
					nextCursor: page.nextCursor,
					status: "idle",
				});
			} catch {
				update({ ...older, status: "failed" });
			}
		},
	})),
);
