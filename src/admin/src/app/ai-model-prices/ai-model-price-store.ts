import { HttpClient, httpResource } from "@angular/common/http";
import { computed, inject, Service, signal } from "@angular/core";
import { firstValueFrom, type Observable } from "rxjs";
import { CONFIGURATION } from "../configuration";
import type {
	AiModelPrice,
	AiModelPriceList,
	AiModelPriceState,
} from "./ai-model-price";

// Provided by the page, so every visit starts with the current prices
@Service({ autoProvided: false })
export class AiModelPriceStore {
	private readonly http = inject(HttpClient);
	private readonly apiUrl = `${inject(CONFIGURATION).apiOrigin}/v1/admin/ai`;
	private readonly url = `${this.apiUrl}/prices`;

	readonly list = httpResource<AiModelPriceList>(() => this.url);
	readonly prices = computed(() =>
		this.list.hasValue() ? this.list.value().prices : [],
	);
	// Without a period the usage ends with the day that is today in Germany
	readonly usage = httpResource<{ readonly to: string }>(
		() => `${this.apiUrl}/usage`,
	);
	readonly today = computed(() =>
		this.usage.hasValue() ? this.usage.value().to : null,
	);
	/** The list could not be loaded again although it may have changed. */
	readonly isOutdated = signal(false);
	private lastRefresh = Promise.resolve(true);

	/** Fails with 409 if the model already has a price from this day on. */
	add(model: string, state: AiModelPriceState): Promise<void> {
		return this.write(this.http.post(this.url, { model, state }));
	}

	/** Fails unless the database still holds the state of the given price. */
	change(price: AiModelPrice, state: AiModelPriceState): Promise<void> {
		return this.write(
			this.http.put(this.priceUrl(price), {
				state,
				expectedState: price.state,
			}),
		);
	}

	/** Fails unless the database still holds the state of the given price. */
	delete(price: AiModelPrice): Promise<void> {
		return this.write(
			this.http.delete(this.priceUrl(price), {
				body: { expectedState: price.state },
			}),
		);
	}

	/** False if that failed, the previous list then stays. */
	refresh(): Promise<boolean> {
		// One after the other, a late answer would bring back an older list
		this.lastRefresh = this.lastRefresh.then(() => this.load());
		return this.lastRefresh;
	}

	private async load(): Promise<boolean> {
		try {
			this.list.set(
				await firstValueFrom(this.http.get<AiModelPriceList>(this.url)),
			);
			this.isOutdated.set(false);
			return true;
		} catch {
			this.isOutdated.set(true);
			return false;
		}
	}

	private async write(request: Observable<unknown>): Promise<void> {
		await firstValueFrom(request);
		await this.refresh();
	}

	private priceUrl({ id }: AiModelPrice): string {
		return `${this.url}/${id}`;
	}
}
