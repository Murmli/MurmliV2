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
	hidden,
	readonly,
	validate,
} from "@angular/forms/signals";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmLabelImports } from "@spartan-ng/helm/label";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { Message } from "../../shared/message/message";
import {
	describeMinimumVersion,
	describePlatform,
} from "../../shared/minimum-version-text";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { validateReason } from "../../shared/reason";
import { ReasonField } from "../../shared/reason-field/reason-field";
import type { PlatformMinimumVersion } from "../minimum-version";
import {
	type MinimumVersionFailure,
	MinimumVersionStore,
} from "../minimum-version-store";
import {
	describeStore,
	excludesMoreVersions,
	readVersion,
} from "../minimum-version-value";

@Component({
	host: { class: "block" },
	imports: [
		ConfirmDialog,
		FormField,
		FormRoot,
		HlmButtonImports,
		HlmLabelImports,
		Message,
		ProgressMessage,
		ReasonField,
	],
	selector: "app-minimum-version-editor",
	templateUrl: "./minimum-version-editor.html",
})
export class MinimumVersionEditor {
	readonly minimum = input.required<PlatformMinimumVersion>();
	readonly isRemoval = input.required<boolean>();
	readonly saved = output();
	readonly cancelled = output();
	protected readonly describeMinimumVersion = describeMinimumVersion;
	protected readonly describeStore = describeStore;
	protected readonly platform = computed(() =>
		describePlatform(this.minimum().platform),
	);
	protected readonly isBusy = computed(
		() => this.status() === "checking" || this.status() === "saving",
	);
	/** Another version can have been entered or loaded since the comparison. */
	protected readonly message = computed(() => {
		const status = this.status();
		return status === "unchanged" &&
			this.minimum().minimumVersion !== this.newVersion()
			? "idle"
			: status;
	});
	protected readonly isRefused = signal(false);
	private readonly store = inject(MinimumVersionStore);
	/** Settled for good once a reload has shown the current state, even if a later one fails. */
	private readonly status = linkedSignal<
		boolean,
		"idle" | "checking" | "saving" | MinimumVersionFailure
	>({
		source: this.store.isOutdated,
		computation: (isOutdated, previous) => {
			const status = previous?.value ?? "idle";
			if (isOutdated) {
				return status;
			}
			if (status === "not-loaded" || status === "outcome-unknown") {
				return "idle";
			}
			return status === "conflict-not-loaded" ? "conflict" : status;
		},
	});
	private readonly destroyRef = inject(DestroyRef);
	// Untracked, so the version loaded after a conflict never replaces the entry
	private readonly draft = linkedSignal(() =>
		untracked(() => ({
			version: this.minimum().minimumVersion ?? "",
			reason: "",
		})),
	);
	protected readonly newVersion = computed(() =>
		this.isRemoval() ? null : this.draft().version.trim(),
	);
	protected readonly reason = computed(() => this.draft().reason.trim());
	protected readonly excludesMoreVersions = computed(() =>
		excludesMoreVersions(this.minimum().minimumVersion, this.newVersion()),
	);
	protected readonly changeForm = form(
		this.draft,
		(path) => {
			readonly(path, { when: () => this.isBusy() });
			hidden(path.version, { when: () => this.isRemoval() });
			validate(path.version, ({ value }) =>
				readVersion(value().trim()) === null
					? { kind: "unreadable" }
					: undefined,
			);
			validateReason(path.reason);
		},
		{
			submission: {
				action: () => this.confirmAndSave(),
				onInvalid: () => {
					this.isRefused.set(true);
					this.changeForm().errorSummary()[0].fieldTree().focusBoundControl();
				},
			},
		},
	);
	private readonly dialog = viewChild.required(ConfirmDialog);

	constructor() {
		afterNextRender(() => this.changeForm().focusBoundControl());
	}

	protected cancel(): void {
		if (!this.isBusy()) {
			this.cancelled.emit();
		}
	}

	private async confirmAndSave(): Promise<undefined> {
		const known = this.minimum();
		const newVersion = this.newVersion();
		if (known.minimumVersion === newVersion) {
			this.status.set("checking");
			this.status.set(await this.store.checkUnchanged(known));
			return;
		}
		this.status.set("idle");
		if (await this.dialog().confirm()) {
			this.status.set("saving");
			const outcome = await this.store.change(known, newVersion, this.reason());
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
