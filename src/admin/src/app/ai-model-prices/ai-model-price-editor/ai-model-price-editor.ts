import { HttpErrorResponse } from "@angular/common/http";
import {
	afterNextRender,
	Component,
	computed,
	inject,
	input,
	linkedSignal,
	output,
	signal,
	untracked,
	viewChild,
} from "@angular/core";
import {
	FormField,
	FormRoot,
	form,
	readonly,
	validate,
} from "@angular/forms/signals";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { DateField } from "../../shared/date-field";
import { hasProblemType } from "../../shared/problem-type";
import {
	type AiModelPrice,
	type AiModelPriceState,
	isSameState,
} from "../ai-model-price";
import { AiModelPriceStore } from "../ai-model-price-store";
import {
	createDraft,
	describeState,
	isDay,
	readAmount,
	readDraft,
} from "../ai-model-price-value";

const priceExists = "tag:murmli.de,2026:ai-model-price-exists";
const priceChanged = "tag:murmli.de,2026:ai-model-price-changed";
const priceNotFound = "tag:murmli.de,2026:ai-model-price-not-found";

@Component({
	imports: [ConfirmDialog, DateField, FormField, FormRoot],
	selector: "app-ai-model-price-editor",
	templateUrl: "./ai-model-price-editor.html",
})
export class AiModelPriceEditor {
	/** Missing for a new price. */
	readonly price = input<AiModelPrice>();
	readonly saved = output();
	readonly cancelled = output();
	protected readonly describeState = describeState;
	protected readonly amounts = ["input", "output"] as const;
	protected readonly status = signal<
		| "idle"
		| "checking"
		| "not-loaded"
		| "unchanged"
		| "exists"
		| "saving"
		| "rejected"
		| "failed"
		| "outcome-unknown"
		| "changed"
		| "deleted"
		| "conflict-not-loaded"
	>("idle");
	protected readonly isBusy = computed(
		() => this.status() === "checking" || this.status() === "saving",
	);
	protected readonly isRefused = signal(false);
	// The price as the person knows it, null for one still to be created.
	// Untracked like the draft, so a refreshed list never changes either unnoticed.
	protected readonly knownPrice = linkedSignal(() =>
		untracked(() => this.price() ?? null),
	);
	private readonly draft = linkedSignal(() =>
		untracked(() => createDraft(this.price())),
	);
	protected readonly model = computed(() => this.draft().model.trim());
	protected readonly newState = computed(() => readDraft(this.draft()));
	protected readonly priceForm = form(
		this.draft,
		(path) => {
			// The dialog shows the live entry, but the one from before the check is sent
			readonly(path, { when: () => this.isBusy() });
			validate(path.model, () =>
				this.model() === "" ? { kind: "missing" } : undefined,
			);
			validate(path.validFrom, ({ value }) =>
				isDay(value()) ? undefined : { kind: "missing" },
			);
			for (const amount of this.amounts) {
				validate(path[amount], ({ value }) => {
					const result = readAmount(value());
					return typeof result === "number" ? undefined : { kind: result };
				});
			}
		},
		{
			submission: {
				action: () => this.confirmAndSave(),
				onInvalid: () => {
					this.isRefused.set(true);
					this.priceForm().errorSummary()[0].fieldTree().focusBoundControl();
				},
			},
		},
	);
	protected readonly store = inject(AiModelPriceStore);
	private readonly dialog = viewChild.required(ConfirmDialog);

	constructor() {
		afterNextRender(() => this.priceForm().focusBoundControl());
	}

	protected cancel(): void {
		if (!this.isBusy()) {
			this.cancelled.emit();
		}
	}

	private async confirmAndSave(): Promise<undefined> {
		const model = this.model();
		const state = this.newState();
		if (
			state !== null &&
			(await this.checkAgainstDatabase(model, state)) &&
			(await this.dialog().confirm())
		) {
			await this.save(model, state);
		}
	}

	// Asks the database only before a refusal, the page can be older
	private async checkAgainstDatabase(
		model: string,
		state: AiModelPriceState,
	): Promise<boolean> {
		if (this.findObstacle(model, state) !== null) {
			this.status.set("checking");
			if (!(await this.store.refresh())) {
				this.status.set("not-loaded");
				return false;
			}
			const known = this.knownPrice();
			const current = this.findCurrentPrice();
			if (known && !(current && isSameState(current.state, known.state))) {
				this.reportConflict();
				return false;
			}
		}
		const obstacle = this.findObstacle(model, state);
		this.status.set(obstacle ?? "idle");
		return obstacle === null;
	}

	private findObstacle(
		model: string,
		state: AiModelPriceState,
	): "unchanged" | "exists" | null {
		const known = this.knownPrice();
		if (known && isSameState(known.state, state)) {
			return "unchanged";
		}
		return this.store
			.prices()
			.some(
				(price) =>
					price.model === model &&
					price.state.validFrom === state.validFrom &&
					price.id !== known?.id,
			)
			? "exists"
			: null;
	}

	private async save(model: string, state: AiModelPriceState): Promise<void> {
		const known = this.knownPrice();
		this.status.set("saving");
		try {
			await (known
				? this.store.change(known, state)
				: this.store.add(model, state));
		} catch (error) {
			await this.reportFailure(error, model, state);
			return;
		}
		this.saved.emit();
	}

	private async reportFailure(
		error: unknown,
		model: string,
		state: AiModelPriceState,
	): Promise<void> {
		if (error instanceof HttpErrorResponse && error.status === 400) {
			this.status.set("rejected");
			return;
		}
		const isLoaded = await this.store.refresh();
		if (hasProblemType(error, priceExists)) {
			this.status.set("exists");
		} else if (
			hasProblemType(error, priceChanged) ||
			hasProblemType(error, priceNotFound)
		) {
			if (isLoaded) {
				this.reportConflict();
			} else {
				this.status.set("conflict-not-loaded");
			}
		} else if (!isLoaded) {
			this.status.set("outcome-unknown");
		} else if (
			// The server may have stored the price although its answer got lost
			this.store
				.prices()
				.some(
					(price) => price.model === model && isSameState(price.state, state),
				)
		) {
			this.saved.emit();
		} else {
			this.status.set("failed");
		}
	}

	private reportConflict(): void {
		const current = this.findCurrentPrice();
		this.knownPrice.set(current);
		this.status.set(current ? "changed" : "deleted");
	}

	private findCurrentPrice(): AiModelPrice | null {
		return (
			this.store.prices().find(({ id }) => id === this.knownPrice()?.id) ?? null
		);
	}
}
