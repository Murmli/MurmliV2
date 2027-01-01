import {
	afterNextRender,
	Component,
	computed,
	DestroyRef,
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
import {
	type AiModelPriceState,
	describeState,
} from "../../shared/ai-model-price-text";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { DateField } from "../../shared/date-field";
import { Message } from "../../shared/message/message";
import { NumberField } from "../../shared/number-field";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { type AiModelPrice, isSameState } from "../ai-model-price";
import {
	type AiModelPriceEntry,
	type AiModelPriceOutcome,
	AiModelPriceStore,
} from "../ai-model-price-store";
import {
	createDraft,
	isDay,
	readAmount,
	readDraft,
} from "../ai-model-price-value";

interface Attempt {
	readonly status: "idle" | "checking" | "saving" | AiModelPriceOutcome;
	/** The price as the person knows it, null for one still to be created. */
	readonly known: AiModelPrice | null;
	/** What was to be saved, the form can differ by now. */
	readonly entry?: AiModelPriceEntry;
}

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
	protected readonly attempt = linkedSignal<boolean, Attempt>({
		source: this.store.isRefreshing,
		computation: (_, previous) =>
			this.settle(
				previous?.value ?? { status: "idle", known: this.price() ?? null },
				// True when the person has waited for the list that is there now
				previous?.source,
			),
	});
	protected readonly isBusy = computed(() => {
		const { status } = this.attempt();
		return status === "checking" || status === "saving";
	});
	protected readonly isRefused = signal(false);
	private readonly destroyRef = inject(DestroyRef);
	// Untracked, so a refreshed list never replaces the entry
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

	/** Once the list is loaded again, it answers what was open and shows the current state after a conflict. */
	private settle(attempt: Attempt, isRequested = false): Attempt {
		const { status, known, entry } = attempt;
		const current = this.store.findCurrentPrice(known);
		if (this.store.isOutdated()) {
			return attempt;
		}
		const settled: Attempt = { status: "idle", known: current };
		const conflict: Attempt = {
			status: current ? "changed" : "deleted",
			known: current,
		};
		const holds = (state?: AiModelPriceState) =>
			current !== null &&
			state !== undefined &&
			isSameState(current.state, state);
		const isOther = known !== null && !holds(known.state);
		// The change of another price loads the list as well, without the person looking for this one
		const isUnnoticed = isOther && !isRequested && !holds(entry?.state);
		const next = isUnnoticed ? conflict : settled;
		switch (status) {
			case "changed":
			case "deleted":
				return conflict;
			case "conflict-not-loaded":
				return isOther ? conflict : settled;
			case "outcome-unknown":
				return isOther && !current ? conflict : next;
			case "not-loaded":
				return next;
			case "exists":
				return entry && this.store.isDayTaken(entry) ? attempt : next;
			case "unchanged":
				return isOther ? conflict : attempt;
			default:
				return attempt;
		}
	}

	private async confirmAndSave(): Promise<undefined> {
		const { known } = this.attempt();
		const state = this.newState();
		if (state === null) {
			return;
		}
		const entry = { known, model: this.model(), state };
		this.attempt.set({ status: "checking", known, entry });
		let outcome = await this.store.check(entry);
		if (outcome === null) {
			this.attempt.set({ status: "idle", known });
			if (!(await this.dialog().confirm())) {
				return;
			}
			this.attempt.set({ status: "saving", known, entry });
			outcome = await this.store.save(entry);
		}
		// Stays busy once saved, or a click before the next rendering would still cancel
		if (outcome !== "saved") {
			this.attempt.set(this.settle({ status: outcome, known, entry }));
		} else if (!this.destroyRef.destroyed) {
			// Angular warns in the console once the person has left the page
			this.saved.emit();
		}
	}
}
