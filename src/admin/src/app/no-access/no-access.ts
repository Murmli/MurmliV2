import { Component, inject, input, signal } from "@angular/core";
import { Session } from "../session/session";

@Component({
	selector: "app-no-access",
	templateUrl: "./no-access.html",
})
export class NoAccess {
	readonly accountId = input.required<string>();
	protected readonly session = inject(Session);
	protected readonly copyStatus = signal<"copied" | "failed" | null>(null);

	protected async copyAccountId(): Promise<void> {
		try {
			await navigator.clipboard.writeText(this.accountId());
			this.copyStatus.set("copied");
		} catch {
			this.copyStatus.set("failed");
		}
	}
}
