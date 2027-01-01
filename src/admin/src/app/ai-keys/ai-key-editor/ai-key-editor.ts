import {
	afterNextRender,
	Component,
	computed,
	DestroyRef,
	inject,
	output,
	signal,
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
import { describeLastCharacters } from "../../shared/ai-key-text";
import { aiProviders, describeProvider } from "../../shared/ai-provider-text";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { AiKeyFailure } from "../ai-key-failure/ai-key-failure";
import { AiKeyStore, type AiKeyFailure as Failure } from "../ai-key-store";
import {
	type AiKeyDraft,
	findNameError,
	isKey,
	readLastCharacters,
} from "../ai-key-value";

@Component({
	host: { class: "block" },
	imports: [
		AiKeyFailure,
		ConfirmDialog,
		FormField,
		FormRoot,
		HlmButtonImports,
		HlmLabelImports,
		Message,
		ProgressMessage,
	],
	selector: "app-ai-key-editor",
	templateUrl: "./ai-key-editor.html",
})
export class AiKeyEditor {
	readonly saved = output();
	readonly cancelled = output();
	protected readonly aiProviders = aiProviders;
	protected readonly describeProvider = describeProvider;
	protected readonly status = signal<"idle" | "saving" | Failure>("idle");
	protected readonly isBusy = computed(() => this.status() === "saving");
	protected readonly isRefused = signal(false);
	private readonly store = inject(AiKeyStore);
	private readonly destroyRef = inject(DestroyRef);
	private readonly draft = signal<AiKeyDraft>({
		provider: aiProviders[0],
		name: "",
		key: "",
	});
	protected readonly provider = computed(() => this.draft().provider);
	protected readonly name = computed(() => this.draft().name.trim());
	protected readonly lastCharacters = computed(() =>
		describeLastCharacters(readLastCharacters(this.draft().key)),
	);
	protected readonly knownKeys = computed(() =>
		this.store.findKeys(this.provider()),
	);
	protected readonly keyForm = form(
		this.draft,
		(path) => {
			readonly(path, { when: () => this.isBusy() });
			// A select knows no readonly
			disabled(path.provider, { when: () => this.isBusy() });
			validate(path.name, () => {
				const error = findNameError(this.name(), this.draft().key);
				return error === null ? undefined : { kind: error };
			});
			validate(path.key, ({ value }) =>
				isKey(value()) ? undefined : { kind: "unreadable" },
			);
		},
		{
			submission: {
				action: () => this.confirmAndSave(),
				onInvalid: () => {
					this.isRefused.set(true);
					this.keyForm().errorSummary()[0].fieldTree().focusBoundControl();
				},
			},
		},
	);
	private readonly dialog = viewChild.required(ConfirmDialog);

	constructor() {
		afterNextRender(() => this.keyForm().focusBoundControl());
	}

	protected cancel(): void {
		if (!this.isBusy()) {
			this.cancelled.emit();
		}
	}

	private async confirmAndSave(): Promise<undefined> {
		const known = this.knownKeys();
		const entry = { ...this.draft(), name: this.name() };
		this.status.set("idle");
		if (await this.dialog().confirm()) {
			this.status.set("saving");
			const outcome = await this.store.add(entry, known);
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
