import { Component, input } from "@angular/core";
import type { Account } from "../account";
import { describeAmount, describeDay } from "../credit-correction-value";

@Component({
	host: { class: "block" },
	selector: "app-account-summary",
	templateUrl: "./account-summary.html",
})
export class AccountSummary {
	readonly account = input.required<Account>();
	protected readonly describeAmount = describeAmount;
	protected readonly describeDay = describeDay;
}
