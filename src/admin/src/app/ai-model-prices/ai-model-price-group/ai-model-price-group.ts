import { DatePipe } from "@angular/common";
import {
	Component,
	computed,
	type ElementRef,
	Injector,
	inject,
	input,
	signal,
	viewChild,
} from "@angular/core";
import { ChangeHistory } from "../../shared/change-history/change-history";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { replaceLostFocus } from "../../shared/lost-focus";
import {
	type AiModelPrice,
	type AiModelPriceChange,
	isSameState,
} from "../ai-model-price";
import { AiModelPriceEditor } from "../ai-model-price-editor/ai-model-price-editor";
import { AiModelPriceStore } from "../ai-model-price-store";
import {
	describeAmount,
	describeChange,
	describeState,
} from "../ai-model-price-value";

@Component({
	host: { class: "block" },
	imports: [AiModelPriceEditor, ChangeHistory, ConfirmDialog, DatePipe],
	selector: "app-ai-model-price-group",
	templateUrl: "./ai-model-price-group.html",
})
export class AiModelPriceGroup {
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
			action: describeChange(change),
			oldValue: change.oldState,
			newValue: change.newState,
			changedAt: change.changedAt,
			changedBy: change.changedBy,
		})),
	);
	// Outside the list of prices, so the form survives when somebody deletes its price
	protected readonly editedPrice = signal<AiModelPrice | null>(null);
	protected readonly isSaved = signal(false);
	protected readonly deletion = signal<{
		readonly status:
			| "running"
			| "succeeded"
			| "changed"
			| "failed"
			| "outcome-unknown";
		readonly validFrom: string;
	} | null>(null);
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
			const { validFrom } = price.state;
			this.deletion.set({ status: "running", validFrom });
			this.deletion.set({ status: await this.tryDeletion(price), validFrom });
			replaceLostFocus(this.injector, this.heading);
		}
	}

	private async tryDeletion(price: AiModelPrice) {
		try {
			await this.store.delete(price);
			return "succeeded";
		} catch {
			if (!(await this.store.refresh())) {
				return "outcome-unknown";
			}
			const current = this.store.prices().find(({ id }) => id === price.id);
			if (!current) {
				return "succeeded";
			}
			return isSameState(current.state, price.state) ? "failed" : "changed";
		}
	}
}
