import { DatePipe } from "@angular/common";
import {
	Component,
	computed,
	type ElementRef,
	Injector,
	inject,
	input,
	linkedSignal,
	signal,
	viewChild,
} from "@angular/core";
import { NgIcon, provideIcons } from "@ng-icons/core";
import { lucideHistory, lucideTrash2 } from "@ng-icons/lucide";
import { HlmBadgeImports } from "@spartan-ng/helm/badge";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { HlmTableImports } from "@spartan-ng/helm/table";
import {
	describeAmount,
	describePriceChange,
	describeState,
} from "../../shared/ai-model-price-text";
import { ChangeHistory } from "../../shared/change-history/change-history";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { replaceLostFocus } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import type { AiModelPrice, AiModelPriceChange } from "../ai-model-price";
import { AiModelPriceEditor } from "../ai-model-price-editor/ai-model-price-editor";
import { AiModelPriceStore } from "../ai-model-price-store";

interface Deletion {
	readonly status:
		| "running"
		| "succeeded"
		| "changed"
		| "failed"
		| "outcome-unknown";
	readonly price: AiModelPrice;
}

@Component({
	host: { class: "block" },
	imports: [
		AiModelPriceEditor,
		ChangeHistory,
		ConfirmDialog,
		DatePipe,
		HlmBadgeImports,
		HlmButtonImports,
		HlmCardImports,
		HlmTableImports,
		Message,
		NgIcon,
		ProgressMessage,
	],
	providers: [provideIcons({ lucideHistory, lucideTrash2 })],
	selector: "app-ai-model-price-group",
	templateUrl: "./ai-model-price-group.html",
})
export class AiModelPriceGroup {
	/** Not made of the model, which may contain spaces. */
	readonly headingId = input.required<string>();
	readonly model = input.required<string>();
	/** The newest day first, empty for a model that only has changes. */
	readonly prices = input.required<readonly AiModelPrice[]>();
	readonly changes = input.required<readonly AiModelPriceChange[]>();
	protected readonly describeAmount = describeAmount;
	protected readonly describeState = describeState;
	private readonly store = inject(AiModelPriceStore);
	protected readonly currentPrice = computed(() => {
		const today = this.store.today();
		return today === null
			? undefined
			: this.prices().find(({ state }) => state.validFrom <= today);
	});
	protected readonly history = computed(() =>
		this.changes().map((change) => ({
			action: describePriceChange(change),
			oldValue: change.oldState,
			newValue: change.newState,
			changedAt: change.changedAt,
			changedBy: change.changedBy,
		})),
	);
	protected readonly isHistoryOpen = signal(false);
	// Outside the list of prices, so the form survives when somebody deletes its price
	protected readonly editedPrice = signal<AiModelPrice | null>(null);
	protected readonly isSaved = signal(false);
	protected readonly deletion = linkedSignal<boolean, Deletion | null>({
		source: this.store.isOutdated,
		computation: (isOutdated, previous) => {
			const deletion = previous?.value ?? null;
			if (isOutdated || deletion?.status !== "outcome-unknown") {
				return deletion;
			}
			return this.store.findCurrentPrice(deletion.price)
				? null
				: { ...deletion, status: "succeeded" };
		},
	});
	protected readonly isDeleting = computed(
		() => this.deletion()?.status === "running",
	);
	private readonly injector = inject(Injector);
	private readonly heading =
		viewChild.required<ElementRef<HTMLElement>>("heading");

	protected edit(price: AiModelPrice): void {
		if (!this.isDeleting()) {
			this.isSaved.set(false);
			this.deletion.set(null);
			this.editedPrice.set(price);
		}
	}

	protected finishEditing(isSaved: boolean): void {
		this.isSaved.set(isSaved);
		this.editedPrice.set(null);
		replaceLostFocus(this.injector, this.heading);
	}

	protected async delete(
		price: AiModelPrice,
		dialog: ConfirmDialog,
	): Promise<void> {
		if (this.isDeleting()) {
			return;
		}
		this.isSaved.set(false);
		this.deletion.set(null);
		if (await dialog.confirm()) {
			this.deletion.set({ status: "running", price });
			this.deletion.set({ status: await this.store.delete(price), price });
			replaceLostFocus(this.injector, this.heading);
		}
	}
}
