import {
	Component,
	type ElementRef,
	input,
	output,
	type Resource,
	viewChild,
} from "@angular/core";
import { RouterLink } from "@angular/router";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { replaceLostFocusAfter } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import type { ListedAccounts } from "../account";

@Component({
	host: { class: "block" },
	imports: [
		HlmButtonImports,
		HlmCardImports,
		Message,
		ProgressMessage,
		RouterLink,
	],
	selector: "app-account-list",
	templateUrl: "./account-list.html",
})
export class AccountList {
	readonly heading = input.required<string>();
	readonly list = input.required<Resource<ListedAccounts | undefined>>();
	/** For a list that can be empty. */
	readonly emptyText = input<string>();
	readonly retried = output();
	private readonly headingElement =
		viewChild.required<ElementRef<HTMLElement>>("headingElement");

	constructor() {
		replaceLostFocusAfter(
			() => this.list().error() !== undefined,
			this.headingElement,
		);
	}
}
