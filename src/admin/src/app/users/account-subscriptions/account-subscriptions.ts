import { DatePipe } from "@angular/common";
import { Component, type ElementRef, inject, viewChild } from "@angular/core";
import { HlmBadge } from "@spartan-ng/helm/badge";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { replaceLostFocusAfter } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { AccountStore } from "../account-store";
import { AccountSubscriptionsStore } from "../account-subscriptions-store";
import { describeRenewal, describeStatus } from "../subscription-value";

@Component({
	host: { class: "mt-6 block" },
	imports: [
		DatePipe,
		HlmBadge,
		HlmButtonImports,
		HlmCardImports,
		Message,
		ProgressMessage,
	],
	providers: [AccountSubscriptionsStore],
	selector: "app-account-subscriptions",
	templateUrl: "./account-subscriptions.html",
})
export class AccountSubscriptions {
	protected readonly store = inject(AccountSubscriptionsStore);
	protected readonly accountStore = inject(AccountStore);
	protected readonly describeStatus = describeStatus;
	protected readonly describeRenewal = describeRenewal;
	private readonly heading =
		viewChild.required<ElementRef<HTMLElement>>("heading");

	constructor() {
		// The button for another try is gone as soon as it starts
		replaceLostFocusAfter(
			() => this.store.status() === "not-loaded",
			this.heading,
		);
	}
}
