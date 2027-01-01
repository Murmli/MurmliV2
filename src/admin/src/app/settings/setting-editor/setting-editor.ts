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
	type ValidationError,
	validate,
} from "@angular/forms/signals";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmLabelImports } from "@spartan-ng/helm/label";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { Message } from "../../shared/message/message";
import { NumberField } from "../../shared/number-field";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import {
	describeText,
	describeValue,
	parseValue,
} from "../../shared/setting-value-text";
import type { Setting } from "../setting";
import { type SettingOutcome, SettingStore } from "../setting-store";
import {
	createDraft,
	describeRange,
	formatValue,
	isInRange,
	readDraft,
} from "../setting-value";

type EntryError = ValidationError.WithoutFieldTree;

@Component({
	host: { class: "block" },
	imports: [
		ConfirmDialog,
		FormField,
		FormRoot,
		HlmButtonImports,
		HlmLabelImports,
		Message,
		NumberField,
		ProgressMessage,
	],
	selector: "app-setting-editor",
	templateUrl: "./setting-editor.html",
})
export class SettingEditor {
	readonly setting = input.required<Setting>();
	readonly title = input.required<string>();
	readonly lowerWarning = input<string>();
	readonly saved = output();
	/** The setting already holds the value stored in the meantime. */
	readonly conflicted = output();
	readonly cancelled = output();
	protected readonly status = signal<
		"idle" | "checking" | "saving" | SettingOutcome
	>("idle");
	protected readonly isBusy = computed(
		() => this.status() === "checking" || this.status() === "saving",
	);
	protected readonly durationParts = [
		"days",
		"hours",
		"minutes",
		"seconds",
	] as const;
	// Untracked, so the value loaded after a conflict never replaces the entry
	private readonly draft = linkedSignal(() =>
		untracked(() => createDraft(this.setting().kind, this.setting().value)),
	);
	private readonly newValue = computed(() =>
		readDraft(this.setting().kind, this.draft()),
	);
	protected readonly settingForm = form(
		this.draft,
		(path) => validate(path, () => this.validateNewValue()),
		{
			submission: {
				action: () => this.confirmAndSave(),
				onInvalid: () => this.settingForm().focusBoundControl(),
			},
		},
	);
	protected readonly range = computed(() => describeRange(this.setting()));
	protected readonly oldValueText = computed(() =>
		describeText(this.setting().kind, this.setting().value),
	);
	protected readonly newValueText = computed(() => {
		const newValue = this.newValue();
		return newValue === null
			? ""
			: describeValue(this.setting().kind, newValue);
	});
	protected readonly isLowered = computed(() => {
		const oldValue = parseValue(this.setting().kind, this.setting().value);
		const newValue = this.newValue();
		return oldValue !== null && newValue !== null && oldValue > newValue;
	});
	private readonly store = inject(SettingStore);
	private readonly destroyRef = inject(DestroyRef);
	private readonly dialog = viewChild.required(ConfirmDialog);

	constructor() {
		afterNextRender(() => this.settingForm().focusBoundControl());
	}

	protected cancel(): void {
		if (!this.isBusy()) {
			this.cancelled.emit();
		}
	}

	private validateNewValue(): EntryError | undefined {
		const newValue = this.newValue();
		if (newValue === null) {
			return { kind: "unreadable" };
		}
		return isInRange(this.setting(), newValue)
			? undefined
			: { kind: "out-of-range" };
	}

	private async confirmAndSave(): Promise<EntryError | undefined> {
		const setting = this.setting();
		const newValue = this.newValue();
		if (newValue === null) {
			return undefined;
		}
		const text = formatValue(setting.kind, newValue);
		if (setting.isValid && text === setting.value) {
			this.status.set("checking");
			return this.finish(await this.store.checkUnchanged(setting));
		}
		if (!(await this.dialog().confirm())) {
			return undefined;
		}
		this.status.set("saving");
		return this.finish(await this.store.change(setting, text));
	}

	private finish(outcome: SettingOutcome): EntryError | undefined {
		// Angular would warn in the console about an output of a page the person has left
		if (this.destroyRef.destroyed) {
			return undefined;
		}
		if (outcome === "saved") {
			// Stays busy, or a click before the next rendering would still cancel
			this.saved.emit();
			return undefined;
		}
		this.status.set(outcome);
		if (outcome === "conflict") {
			this.conflicted.emit();
		}
		return outcome === "unchanged" || outcome === "rejected"
			? { kind: outcome }
			: undefined;
	}
}
