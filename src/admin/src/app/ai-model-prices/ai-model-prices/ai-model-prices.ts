import {
	Component,
	computed,
	type ElementRef,
	Injector,
	inject,
	linkedSignal,
	signal,
	viewChild,
} from "@angular/core";
import { RouterLink } from "@angular/router";
import { NgIcon, provideIcons } from "@ng-icons/core";
import { lucidePlus } from "@ng-icons/lucide";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import {
	replaceLostFocus,
	replaceLostFocusAfter,
} from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { AiModelPriceEditor } from "../ai-model-price-editor/ai-model-price-editor";
import { AiModelPriceGroup } from "../ai-model-price-group/ai-model-price-group";
import { AiModelPriceStore } from "../ai-model-price-store";

@Component({
	imports: [
		AiModelPriceEditor,
		AiModelPriceGroup,
		HlmButtonImports,
		HlmCardImports,
		Message,
		NgIcon,
		ProgressMessage,
		RouterLink,
	],
	providers: [AiModelPriceStore, provideIcons({ lucidePlus })],
	selector: "app-ai-model-prices",
	templateUrl: "./ai-model-prices.html",
})
export class AiModelPrices {
	protected readonly store = inject(AiModelPriceStore);
	protected readonly groups = computed(() => {
		if (!this.store.list.hasValue()) {
			return null;
		}
		const { prices, changes } = this.store.list.value();
		// A model whose last price was deleted only has changes
		const models = new Set([...prices, ...changes].map(({ model }) => model));
		return [...models].sort().map((model) => ({
			model,
			prices: prices.filter((price) => price.model === model),
			changes: changes.filter((change) => change.model === model),
		}));
	});
	protected readonly isRefreshing = signal(false);
	protected readonly isAdding = signal(false);
	// Until the list changes again, the message does not say which price it means
	protected readonly isAdded = linkedSignal(() => {
		this.groups();
		return false;
	});
	private readonly injector = inject(Injector);
	private readonly heading =
		viewChild.required<ElementRef<HTMLElement>>("heading");
	private readonly addButton = viewChild<ElementRef<HTMLElement>>("addButton");

	constructor() {
		replaceLostFocusAfter(this.store.isOutdated, this.heading);
		replaceLostFocusAfter(this.store.hasTodayFailed, this.heading);
	}

	protected async refresh(): Promise<void> {
		if (!this.isRefreshing()) {
			this.isRefreshing.set(true);
			await this.store.refresh();
			this.isRefreshing.set(false);
		}
	}

	protected add(): void {
		this.isAdded.set(false);
		this.isAdding.set(true);
	}

	protected finishAdding(isAdded: boolean): void {
		this.isAdded.set(isAdded);
		this.isAdding.set(false);
		replaceLostFocus(this.injector, this.addButton);
	}
}
