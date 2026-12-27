import {
	HttpClient,
	HttpErrorResponse,
	httpResource,
} from "@angular/common/http";
import { inject } from "@angular/core";
import {
	patchState,
	signalStore,
	withComputed,
	withMethods,
	withProps,
	withState,
} from "@ngrx/signals";
import { firstValueFrom } from "rxjs";
import { CONFIGURATION } from "../configuration";
import { hasProblemType } from "../shared/problem-type";
import { sequential } from "../shared/sequential";
import {
	type AiModelPrice,
	type AiModelPriceList,
	type AiModelPriceState,
	isSameState,
} from "./ai-model-price";

export type AiModelPriceOutcome =
	| "not-loaded"
	| "unchanged"
	| "exists"
	| "saved"
	| "rejected"
	| "failed"
	| "outcome-unknown"
	| "changed"
	| "deleted"
	| "conflict-not-loaded";

interface AiModelPriceEntry {
	/** The price as the person knows it, null for one still to be created. */
	readonly known: AiModelPrice | null;
	readonly model: string;
	readonly state: AiModelPriceState;
}

// Provided by the page, so every visit starts with the current prices
export const AiModelPriceStore = signalStore(
	withState({
		/** The list could not be loaded again although it may have changed. */
		isOutdated: false,
	}),
	withProps(() => {
		const apiUrl = `${inject(CONFIGURATION).apiOrigin}/v1/admin/ai`;
		const list = httpResource<AiModelPriceList>(() => `${apiUrl}/prices`);
		return {
			_url: `${apiUrl}/prices`,
			_list: list,
			list: list.asReadonly(),
			// Without a period the usage ends with the day that is today in Germany
			_usage: httpResource<{ readonly to: string }>(() => `${apiUrl}/usage`),
		};
	}),
	withComputed(({ list, _usage }) => ({
		_prices: () => (list.hasValue() ? list.value().prices : []),
		answeredModels: () => (list.hasValue() ? list.value().answeredModels : []),
		configuredModels: () =>
			list.hasValue() ? list.value().configuredModels : [],
		today: () => (_usage.hasValue() ? _usage.value().to : null),
		isTodayLoading: () => _usage.isLoading(),
		/** Also while it is loaded again. */
		hasTodayFailed: () => _usage.error() !== undefined,
	})),
	withMethods((store, http = inject(HttpClient)) => {
		/** False if that failed, the previous list then stays. */
		const refresh = sequential(async () => {
			try {
				store._list.set(
					await firstValueFrom(http.get<AiModelPriceList>(store._url)),
				);
				patchState(store, { isOutdated: false });
				return true;
			} catch {
				patchState(store, { isOutdated: true });
				return false;
			}
		});

		const priceUrl = ({ id }: AiModelPrice) => `${store._url}/${id}`;

		const findCurrentPrice = (known: AiModelPrice | null) =>
			store._prices().find(({ id }) => id === known?.id) ?? null;

		function findObstacle({ known, model, state }: AiModelPriceEntry) {
			if (known && isSameState(known.state, state)) {
				return "unchanged";
			}
			return store
				._prices()
				.some(
					(price) =>
						price.model === model &&
						price.state.validFrom === state.validFrom &&
						price.id !== known?.id,
				)
				? "exists"
				: null;
		}

		return {
			reload: () => store._list.reload(),
			reloadToday: () => store._usage.reload(),
			refresh,
			findCurrentPrice,
			/** Null if nothing speaks against the entry. Asks the database only before a refusal, the page can be older. */
			async check(
				entry: AiModelPriceEntry,
			): Promise<AiModelPriceOutcome | null> {
				const { known } = entry;
				if (findObstacle(entry) !== null) {
					if (!(await refresh())) {
						return "not-loaded";
					}
					const current = findCurrentPrice(known);
					if (known && !(current && isSameState(current.state, known.state))) {
						return current ? "changed" : "deleted";
					}
				}
				return findObstacle(entry);
			},
			/** Changes a known price only if the database still holds its state. */
			async save({
				known,
				model,
				state,
			}: AiModelPriceEntry): Promise<AiModelPriceOutcome> {
				try {
					await firstValueFrom(
						known
							? http.put(priceUrl(known), { state, expectedState: known.state })
							: http.post(store._url, { model, state }),
					);
					await refresh();
					return "saved";
				} catch (error) {
					if (error instanceof HttpErrorResponse && error.status === 400) {
						return "rejected";
					}
					const isLoaded = await refresh();
					if (hasProblemType(error, "ai-model-price-exists")) {
						return "exists";
					}
					if (
						hasProblemType(error, "ai-model-price-changed") ||
						hasProblemType(error, "ai-model-price-not-found")
					) {
						if (!isLoaded) {
							return "conflict-not-loaded";
						}
						return findCurrentPrice(known) ? "changed" : "deleted";
					}
					if (!isLoaded) {
						return "outcome-unknown";
					}
					// The server may have stored the price although its answer got lost
					return store
						._prices()
						.some(
							(price) =>
								price.model === model && isSameState(price.state, state),
						)
						? "saved"
						: "failed";
				}
			},
			/** Deletes the price only if the database still holds its state. */
			async delete(price: AiModelPrice) {
				try {
					await firstValueFrom(
						http.delete(priceUrl(price), {
							body: { expectedState: price.state },
						}),
					);
					await refresh();
					return "succeeded";
				} catch {
					if (!(await refresh())) {
						return "outcome-unknown";
					}
					const current = findCurrentPrice(price);
					if (!current) {
						return "succeeded";
					}
					return isSameState(current.state, price.state) ? "failed" : "changed";
				}
			},
		};
	}),
);
