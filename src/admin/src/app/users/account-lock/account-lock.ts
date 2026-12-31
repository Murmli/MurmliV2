import {
	Component,
	computed,
	type ElementRef,
	inject,
	input,
	signal,
	viewChild,
} from "@angular/core";
import { FormRoot, form, readonly } from "@angular/forms/signals";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { ChangeHistory } from "../../shared/change-history/change-history";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { replaceLostFocusAfter } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { validateReason } from "../../shared/reason";
import { ReasonField } from "../../shared/reason-field/reason-field";
import type { ChangeFailure } from "../../shared/stored-change";
import type { AccountAiLockStore } from "../account-ai-lock-store";
import type { AccountLockStore } from "../account-lock-store";
import { describeLockChange } from "../account-lock-value";
import { AccountStore } from "../account-store";

/** What locking and lifting do and why neither is allowed, says the page in elements marked with `lockEffect`, `liftEffect` and `blockedReason`. */
@Component({
	host: { class: "block" },
	imports: [
		ChangeHistory,
		ConfirmDialog,
		FormRoot,
		HlmButtonImports,
		HlmCardImports,
		Message,
		ProgressMessage,
		ReasonField,
	],
	selector: "app-account-lock",
	templateUrl: "./account-lock.html",
})
export class AccountLock {
	readonly heading = input.required<string>();
	readonly lockedText = input.required<string>();
	readonly unlockedText = input.required<string>();
	readonly lockLabel = input.required<string>();
	readonly liftLabel = input.required<string>();
	readonly store =
		input.required<
			InstanceType<typeof AccountAiLockStore | typeof AccountLockStore>
		>();
	/** Whether the person may neither lock nor lift. */
	readonly isBlocked = input.required<boolean>();
	protected readonly account = inject(AccountStore).account;
	protected readonly status = signal<
		"idle" | "saving" | "locked" | "lifted" | "missing" | ChangeFailure
	>("idle");
	protected readonly isRefused = signal(false);
	protected readonly reason = signal("");
	protected readonly reasonForm = form(
		this.reason,
		(path) => {
			readonly(path, { when: () => this.status() === "saving" });
			validateReason(path);
		},
		{
			submission: {
				action: () => this.confirmAndSave(),
				onInvalid: () => {
					this.status.set("idle");
					this.isRefused.set(true);
					this.reasonForm().focusBoundControl();
				},
			},
		},
	);
	protected readonly history = computed(
		() =>
			this.store()
				.details()
				?.changes.map((change) => ({
					action: describeLockChange(change),
					reason: change.reason,
					changedAt: change.changedAt,
					changedBy: change.changedBy,
				})) ?? [],
	);
	private readonly headingElement =
		viewChild.required<ElementRef<HTMLElement>>("headingElement");
	private readonly confirmation = viewChild(ConfirmDialog);

	constructor() {
		// The form and the button for loading again replace each other
		replaceLostFocusAfter(
			() => this.confirmation() !== undefined,
			this.headingElement,
		);
		replaceLostFocusAfter(() => this.store().hasFailed(), this.headingElement);
	}

	protected async load(): Promise<void> {
		// While an outcome is unknown, the state shown is the one from before the change
		const isLocked = !this.store().details()?.isLocked;
		await this.store().load();
		if (this.status() === "outcome-unknown" && !this.store().hasFailed()) {
			this.finish(
				isLocked,
				this.store().details()?.isLocked === isLocked ? "saved" : "failed",
			);
		}
	}

	private async confirmAndSave(): Promise<undefined> {
		this.status.set("idle");
		const isLocked = !this.store().details()?.isLocked;
		if (await this.confirmation()?.confirm()) {
			this.status.set("saving");
			this.finish(
				isLocked,
				await this.store().change(isLocked, this.reason().trim()),
			);
		}
	}

	private finish(
		isLocked: boolean,
		outcome: "saved" | "missing" | ChangeFailure,
	): void {
		if (outcome === "saved") {
			this.status.set(isLocked ? "locked" : "lifted");
			this.reasonForm().reset("");
			this.isRefused.set(false);
		} else {
			this.status.set(outcome);
		}
	}
}
