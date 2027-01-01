import {
	Component,
	computed,
	type ElementRef,
	inject,
	input,
	viewChild,
} from "@angular/core";
import { FormRoot } from "@angular/forms/signals";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { ChangeHistory } from "../../shared/change-history/change-history";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { replaceLostFocusAfter } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { ReasonField } from "../../shared/reason-field/reason-field";
import { createSwitchForm } from "../../shared/switch-form";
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
	protected readonly switchForm = createSwitchForm<"missing">({
		isOn: () => this.store().details()?.isLocked,
		isOutdated: () => this.store().hasFailed(),
		reload: () => this.store().load(),
		confirm: () => this.confirmation()?.confirm(),
		change: (isLocked, reason) => this.store().change(isLocked, reason),
	});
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
}
