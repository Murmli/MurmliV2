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
	disabled,
	FormField,
	FormRoot,
	form,
	readonly,
	validate,
} from "@angular/forms/signals";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmLabelImports } from "@spartan-ng/helm/label";
import { type AiModelChoice, describeModel } from "../../shared/ai-model-text";
import { aiProviders, describeProvider } from "../../shared/ai-provider-text";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { type AiActionModel, isSameModel } from "../ai-model";
import { AiModelFailure } from "../ai-model-failure/ai-model-failure";
import {
	AiModelStore,
	type AiModelFailure as Failure,
} from "../ai-model-store";
import { findModelError } from "../ai-model-value";

@Component({
	host: { class: "block" },
	imports: [
		AiModelFailure,
		ConfirmDialog,
		FormField,
		FormRoot,
		HlmButtonImports,
		HlmLabelImports,
		Message,
		ProgressMessage,
	],
	selector: "app-ai-model-editor",
	templateUrl: "./ai-model-editor.html",
})
export class AiModelEditor {
	readonly action = input.required<AiActionModel>();
	readonly title = input.required<string>();
	readonly saved = output();
	readonly cancelled = output();
	protected readonly aiProviders = aiProviders;
	protected readonly describeModel = describeModel;
	protected readonly describeProvider = describeProvider;
	protected readonly status = signal<"idle" | "checking" | "saving" | Failure>(
		"idle",
	);
	protected readonly isBusy = computed(
		() => this.status() === "checking" || this.status() === "saving",
	);
	protected readonly isRefused = signal(false);
	private readonly store = inject(AiModelStore);
	private readonly destroyRef = inject(DestroyRef);
	// Untracked, so the model loaded after a conflict never replaces the entry
	private readonly draft = linkedSignal<AiModelChoice>(() =>
		untracked(
			() => this.action().model ?? { provider: aiProviders[0], model: "" },
		),
	);
	protected readonly newModel = computed(() => ({
		...this.draft(),
		model: this.draft().model.trim(),
	}));
	protected readonly modelForm = form(
		this.draft,
		(path) => {
			readonly(path, { when: () => this.isBusy() });
			// A select knows no readonly
			disabled(path.provider, { when: () => this.isBusy() });
			validate(path.model, () => {
				const error = findModelError(this.newModel().model);
				return error === null ? undefined : { kind: error };
			});
		},
		{
			submission: {
				action: () => this.confirmAndSave(),
				onInvalid: () => {
					this.isRefused.set(true);
					this.modelForm().errorSummary()[0].fieldTree().focusBoundControl();
				},
			},
		},
	);
	private readonly dialog = viewChild.required(ConfirmDialog);

	constructor() {
		afterNextRender(() => this.modelForm().focusBoundControl());
	}

	protected cancel(): void {
		if (!this.isBusy()) {
			this.cancelled.emit();
		}
	}

	private async confirmAndSave(): Promise<undefined> {
		const known = this.action();
		const model = this.newModel();
		if (isSameModel(known.model, model)) {
			this.status.set("checking");
			this.status.set(await this.store.checkUnchanged(known));
			return;
		}
		this.status.set("idle");
		if (await this.dialog().confirm()) {
			this.status.set("saving");
			const outcome = await this.store.change(known, model);
			// Stays busy once saved, or a click before the next rendering would still cancel
			if (outcome !== "saved") {
				this.status.set(outcome);
			} else if (!this.destroyRef.destroyed) {
				// Angular warns in the console once the person has left the page
				this.saved.emit();
			}
		}
	}
}
