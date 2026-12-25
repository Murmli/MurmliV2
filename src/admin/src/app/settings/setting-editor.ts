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
	type ValidationError,
	validate,
} from "@angular/forms/signals";
import { ConfirmDialog } from "../shared/confirm-dialog";
import type { Setting } from "./setting";
import { SettingStore } from "./setting-store";
import {
	createDraft,
	describeRange,
	describeText,
	describeValue,
	formatValue,
	isInRange,
	parseValue,
	readDraft,
} from "./setting-value";

type EntryError = ValidationError.WithoutFieldTree;

const settingChanged = "tag:murmli.de,2026:setting-changed";
const settingValueInvalid = "tag:murmli.de,2026:setting-value-invalid";

@Component({
	imports: [ConfirmDialog, FormField, FormRoot],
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
		| "idle"
		| "checking"
		| "not-loaded"
		| "saving"
		| "failed"
		| "outcome-unknown"
		| "conflict"
		| "conflict-not-loaded"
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
			return this.checkUnchanged(setting);
		}
		return (await this.dialog().confirm())
			? this.save(setting, text)
			: undefined;
	}

	// The page can be older than the database
	private async checkUnchanged({
		name,
		storedValue,
	}: Setting): Promise<EntryError | undefined> {
		this.status.set("checking");
		try {
			const current = await this.store.refresh(name);
			if (current.storedValue === storedValue) {
				this.status.set("idle");
				return { kind: "unchanged" };
			}
			this.reportConflict();
		} catch {
			this.status.set("not-loaded");
		}
		return undefined;
	}

	private async save(
		setting: Setting,
		text: string,
	): Promise<EntryError | undefined> {
		this.status.set("saving");
		try {
			await this.store.change(setting, text);
		} catch (error) {
			if (hasProblemType(error, settingValueInvalid)) {
				this.status.set("idle");
				return { kind: "rejected" };
			}
			await (hasProblemType(error, settingChanged)
				? this.loadCurrentValue(setting)
				: this.findOutcome(setting, text));
			return undefined;
		}
		this.saved.emit();
		return undefined;
	}

	private async loadCurrentValue({ name }: Setting): Promise<void> {
		try {
			await this.store.refresh(name);
			this.reportConflict();
		} catch {
			this.status.set("conflict-not-loaded");
		}
	}

	private reportConflict(): void {
		this.status.set("conflict");
		this.conflicted.emit();
	}

	// The server may have stored the value although its answer got lost
	private async findOutcome({ name }: Setting, text: string): Promise<void> {
		try {
			// Not from the input, which changes only with the next rendering
			const { storedValue } = await this.store.refresh(name);
			if (storedValue === text) {
				this.saved.emit();
			} else {
				this.status.set("failed");
			}
		} catch {
			this.status.set("outcome-unknown");
		}
	}
}

function hasProblemType(error: unknown, type: string): boolean {
	return error instanceof HttpErrorResponse && error.error?.type === type;
}
