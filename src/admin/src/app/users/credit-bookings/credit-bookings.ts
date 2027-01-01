import { Component, type ElementRef, inject, viewChild } from "@angular/core";
import { HlmBadge } from "@spartan-ng/helm/badge";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { ChangeEntry } from "../../shared/change-entry/change-entry";
import { describeSignedAmount } from "../../shared/credit-amount-text";
import { replaceLostFocusAfter } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { AccountCreditsStore } from "../account-credits-store";
import { describeKind, describeOccasion } from "../credit-booking-value";

/** Takes the bookings from the store of the page around it. */
@Component({
	host: { class: "block" },
	imports: [ChangeEntry, HlmBadge, HlmButtonImports, Message, ProgressMessage],
	selector: "app-credit-bookings",
	templateUrl: "./credit-bookings.html",
})
export class CreditBookings {
	protected readonly store = inject(AccountCreditsStore);
	protected readonly describeKind = describeKind;
	protected readonly describeOccasion = describeOccasion;
	protected readonly describeSignedAmount = describeSignedAmount;
	private readonly list = viewChild.required<ElementRef<HTMLElement>>("list");

	constructor() {
		// The button is gone once there are no older ones
		replaceLostFocusAfter(() => this.store.nextCursor() !== null, this.list);
	}
}
