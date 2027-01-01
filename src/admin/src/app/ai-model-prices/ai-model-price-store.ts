import {
	HttpClient,
	HttpErrorResponse,
	httpResource,
} from "@angular/common/http";
import { inject } from "@angular/core";
import {
	signalStore,
	withComputed,
	withMethods,
	withProps,
} from "@ngrx/signals";
import { firstValueFrom } from "rxjs";
import { CONFIGURATION } from "../configuration";
import type { AiModelPriceState } from "../shared/ai-model-price-text";
import { hasProblemType } from "../shared/problem-type";
import { withRefreshableList } from "../shared/refreshable-list";
import {
	type AiModelPrice,
	type AiModelPriceList,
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

export interface AiModelPriceEntry {
	/** The price as the person knows it, null for one still to be created. */
	readonly known: AiModelPrice | null;
	readonly model: string;
	readonly state: AiModelPriceState;
}

// Provided by the page, so every visit starts with the current prices
export const AiModelPriceStore = signalStore(
	withRefreshableList<AiModelPriceList>("/v1/admin/ai/prices"),
	withProps(() => {
		const { apiOrigin } = inject(CONFIGURATION);
		return {
			// Without a period the usage ends with the day that is today in Germany
			_usage: httpResource<{ readonly to: string }>(
				() => `${apiOrigin}/v1/admin/ai/usage`,
			),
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
		const priceUrl = ({ id }: AiModelPrice) => `${store._url}/${id}`;

		const findCurrentPrice = (known: AiModelPrice | null) =>
			store._prices().find(({ id }) => id === known?.id) ?? null;

		/** By another price than the one to be changed. */
		const isDayTaken = ({ known, model, state }: AiModelPriceEntry) =>
			store
				._prices()
				.some(
					(price) =>
						price.model === model &&
						price.state.validFrom === state.validFrom &&
						price.id !== known?.id,
				);

		function findObstacle(entry: AiModelPriceEntry) {
			const { known, state } = entry;
			if (known && isSameState(known.state, state)) {
				return "unchanged";
			}
			return isDayTaken(entry) ? "exists" : null;
		}

		return {
			reloadToday: () => store._usage.reload(),
			findCurrentPrice,
			isDayTaken,
			/** Null if nothing speaks against the entry. Asks the database only before a refusal, the page can be older. */
			async check(
				entry: AiModelPriceEntry,
			): Promise<AiModelPriceOutcome | null> {
				const { known } = entry;
				if (findObstacle(entry) !== null) {
					if (!(await store._refresh())) {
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
			async save(entry: AiModelPriceEntry): Promise<AiModelPriceOutcome> {
				const { known, model, state } = entry;
				try {
					await firstValueFrom(
						known
							? http.put(priceUrl(known), { state, expectedState: known.state })
							: http.post(store._url, { model, state }),
					);
					await store._refresh();
					return "saved";
				} catch (error) {
					if (error instanceof HttpErrorResponse && error.status === 400) {
						return "rejected";
					}
					const isLoaded = await store._refresh();
					if (
						hasProblemType(error, "ai-model-price-exists") &&
						(!isLoaded || isDayTaken(entry))
					) {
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
					await store._refresh();
					return "succeeded";
				} catch {
					if (!(await store._refresh())) {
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
