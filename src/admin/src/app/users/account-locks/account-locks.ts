import { Component, computed, inject } from "@angular/core";
import { RouterLink } from "@angular/router";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { Message } from "../../shared/message/message";
import { AccountAiLockStore } from "../account-ai-lock-store";
import { AccountLock } from "../account-lock/account-lock";
import { AccountLockStore } from "../account-lock-store";
import { AccountStore } from "../account-store";

@Component({
	host: { class: "mt-6 grid gap-6" },
	imports: [AccountLock, HlmCardImports, Message, RouterLink],
	providers: [AccountAiLockStore, AccountLockStore],
	selector: "app-account-locks",
	templateUrl: "./account-locks.html",
})
export class AccountLocks {
	protected readonly aiLock = inject(AccountAiLockStore);
	protected readonly accountLock = inject(AccountLockStore);
	protected readonly accountStore = inject(AccountStore);
	/** The role is no obstacle to lifting: an account can get it in the database although it is locked. */
	protected readonly isLockPreventedByRole = computed(() => {
		const lock = this.accountLock.details();
		return lock?.hasAdminRole === true && !lock.isLocked;
	});
}
