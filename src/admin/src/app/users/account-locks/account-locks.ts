import { Component, inject } from "@angular/core";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { Message } from "../../shared/message/message";
import { AccountAiLockStore } from "../account-ai-lock-store";
import { AccountLock } from "../account-lock/account-lock";
import { AccountStore } from "../account-store";

@Component({
	host: { class: "mt-6 grid gap-6" },
	imports: [AccountLock, HlmCardImports, Message],
	providers: [AccountAiLockStore],
	selector: "app-account-locks",
	templateUrl: "./account-locks.html",
})
export class AccountLocks {
	protected readonly aiLock = inject(AccountAiLockStore);
	protected readonly accountStore = inject(AccountStore);
}
