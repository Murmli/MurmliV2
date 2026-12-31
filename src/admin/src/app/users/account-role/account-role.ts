import {
	Component,
	computed,
	type ElementRef,
	inject,
	signal,
	viewChild,
} from "@angular/core";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { Session } from "../../session/session";
import { ChangeHistory } from "../../shared/change-history/change-history";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { replaceLostFocusAfter } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import type { ChangeFailure } from "../../shared/stored-change";
import { AccountRoleStore } from "../account-role-store";
import { describeRoleChange } from "../account-role-value";
import { AccountStore } from "../account-store";

@Component({
	host: { class: "mt-6 block" },
	imports: [
		ChangeHistory,
		ConfirmDialog,
		HlmButtonImports,
		HlmCardImports,
		Message,
		ProgressMessage,
	],
	providers: [AccountRoleStore],
	selector: "app-account-role",
	templateUrl: "./account-role.html",
})
export class AccountRole {
	protected readonly store = inject(AccountRoleStore);
	protected readonly account = inject(AccountStore).account;
	private readonly session = inject(Session);
	protected readonly isOwnAccount = computed(() => {
		const state = this.session.state();
		return (
			state.status === "signed-in" &&
			state.accountId === this.account()?.accountId
		);
	});
	protected readonly status = signal<
		"idle" | "saving" | "granted" | "revoked" | "missing" | ChangeFailure
	>("idle");
	protected readonly history = computed(
		() =>
			this.store.details()?.changes.map((change) => ({
				action: describeRoleChange(change),
				changedAt: change.changedAt,
				changedBy: change.changedBy,
			})) ?? [],
	);
	private readonly heading =
		viewChild.required<ElementRef<HTMLElement>>("heading");
	private readonly confirmation = viewChild(ConfirmDialog);

	constructor() {
		// The buttons for the change and for loading again replace each other
		replaceLostFocusAfter(
			() => this.confirmation() !== undefined,
			this.heading,
		);
		replaceLostFocusAfter(this.store.hasFailed, this.heading);
	}

	protected async change(isGranted: boolean): Promise<void> {
		if (this.status() === "saving") {
			return;
		}
		this.status.set("idle");
		if (await this.confirmation()?.confirm()) {
			this.status.set("saving");
			const outcome = await this.store.change(isGranted);
			if (outcome === "saved") {
				this.status.set(isGranted ? "granted" : "revoked");
			} else {
				this.status.set(outcome);
			}
		}
	}
}
