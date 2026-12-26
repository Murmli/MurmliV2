import { Component, inject, input, signal } from "@angular/core";
import { NgIcon, provideIcons } from "@ng-icons/core";
import {
	lucideCircleUserRound,
	lucideCopy,
	lucideLogOut,
} from "@ng-icons/lucide";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmDropdownMenuImports } from "@spartan-ng/helm/dropdown-menu";
import { Session } from "../../session/session";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";

@Component({
	host: { class: "contents" },
	imports: [
		HlmButtonImports,
		HlmDropdownMenuImports,
		Message,
		NgIcon,
		ProgressMessage,
	],
	providers: [
		provideIcons({ lucideCircleUserRound, lucideCopy, lucideLogOut }),
	],
	selector: "app-account-menu",
	templateUrl: "./account-menu.html",
})
export class AccountMenu {
	readonly accountId = input.required<string>();
	private readonly session = inject(Session);
	protected readonly copyOutcome = signal<"copied" | "failed" | null>(null);
	protected readonly signOutStatus = signal<"idle" | "running" | "failed">(
		"idle",
	);

	protected forgetOutcomes(): void {
		this.copyOutcome.set(null);
		this.signOutStatus.update((status) =>
			status === "failed" ? "idle" : status,
		);
	}

	protected async copyAccountId(): Promise<void> {
		try {
			await navigator.clipboard.writeText(this.accountId());
			this.copyOutcome.set("copied");
		} catch {
			this.copyOutcome.set("failed");
		}
	}

	protected async signOut(): Promise<void> {
		if (this.signOutStatus() === "running") {
			return;
		}
		this.signOutStatus.set("running");
		try {
			await this.session.signOut();
		} catch {
			this.signOutStatus.set("failed");
		}
	}
}
