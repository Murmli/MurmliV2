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
import { RouterLink } from "@angular/router";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmLabelImports } from "@spartan-ng/helm/label";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { DateField } from "../../shared/date-field";
import { Message } from "../../shared/message/message";
import { NumberField } from "../../shared/number-field";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import type { AiModelPrice } from "../ai-model-price";
import {
	type AiModelPriceOutcome,
	AiModelPriceStore,
} from "../ai-model-price-store";
import {
	createDraft,
	describeState,
	isDay,
	readAmount,
	readDraft,
} from "../ai-model-price-value";

@Component({
	host: { class: "block" },
	imports: [
		ConfirmDialog,
		DateField,
		FormField,
		FormRoot,
		HlmButtonImports,
		HlmLabelImports,
		Message,
		NumberField,
		ProgressMessage,
		RouterLink,
	],
	selector: "app-ai-model-price-editor",
	templateUrl: "./ai-model-price-editor.html",
})
export class AiModelPriceEditor {
	/** Missing for a new price. */
	readonly price = input<AiModelPrice>();
	readonly saved = output();
	readonly cancelled = output();
	protected readonly store = inject(AiModelPriceStore);
	protected readonly describeState = describeState;
	protected readonly amounts = ["input", "output"] as const;
	protected readonly modelLists = [
		"configuredModels",
		"answeredModels",
	] as const;
	protected readonly status = signal<
		"idle" | "checking" | "saving" | AiModelPriceOutcome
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
		untracked(() => {
			const price = this.price();
			const configuredModels = this.store.configuredModels();
			return createDraft(
				price?.model ??
					(configuredModels.length === 1 ? configuredModels[0] : ""),
				price?.state,
			);
		}),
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
	private readonly dialog = viewChild.required(ConfirmDialog);

	constructor() {
		afterNextRender(() => this.priceForm().focusBoundControl());
	}

	protected enterModel(model: string): void {
		if (!this.isBusy()) {
			this.priceForm.model().value.set(model);
		}
	}

	protected cancel(): void {
		if (!this.isBusy()) {
			this.cancelled.emit();
		}
	}

	private async confirmAndSave(): Promise<undefined> {
		const known = this.knownPrice();
		const state = this.newState();
		if (state === null) {
			return;
		}
		const entry = { known, model: this.model(), state };
		this.status.set("checking");
		let outcome = await this.store.check(entry);
		this.status.set(outcome ?? "idle");
		if (outcome === null && (await this.dialog().confirm())) {
			this.status.set("saving");
			outcome = await this.store.save(entry);
			// Stays busy once saved, or a click before the next rendering would still cancel
			if (outcome !== "saved") {
				this.status.set(outcome);
			}
		}
		if (outcome === "saved") {
			this.saved.emit();
		} else if (outcome === "changed" || outcome === "deleted") {
			this.knownPrice.set(this.store.findCurrentPrice(known));
		}
	}
}
