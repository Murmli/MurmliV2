import { DatePipe } from "@angular/common";
import {
	Component,
	computed,
	type ElementRef,
	inject,
	viewChild,
} from "@angular/core";
import { RouterLink } from "@angular/router";
import { NgIcon, provideIcons } from "@ng-icons/core";
import { lucideChevronRight } from "@ng-icons/lucide";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { HlmTableImports } from "@spartan-ng/helm/table";
import { DayChart } from "../../shared/day-chart/day-chart";
import { replaceLostFocusAfter } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { PeriodChoice } from "../../shared/period-choice/period-choice";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { ScrollRegion } from "../../shared/scroll-region";
import { AccountAiUsageStore } from "../account-ai-usage-store";
import { describeAmount } from "../credit-correction-value";

@Component({
	host: { class: "mt-6 block" },
	imports: [
		DatePipe,
		DayChart,
		HlmButtonImports,
		HlmCardImports,
		HlmTableImports,
		Message,
		NgIcon,
		PeriodChoice,
		ProgressMessage,
		RouterLink,
		ScrollRegion,
	],
	providers: [AccountAiUsageStore, provideIcons({ lucideChevronRight })],
	selector: "app-account-ai-usage",
	templateUrl: "./account-ai-usage.html",
})
export class AccountAiUsage {
	protected readonly store = inject(AccountAiUsageStore);
	protected readonly chartValues = computed(
		() =>
			this.store.report()?.days.map(({ day, orders }) => ({
				day,
				value: orders,
				isComplete: true,
			})) ?? [],
	);
	private readonly heading =
		viewChild.required<ElementRef<HTMLElement>>("heading");

	constructor() {
		replaceLostFocusAfter(this.store.hasFailed, this.heading);
	}

	protected describeOrders(orders: number | null): string {
		return describeAmount(orders ?? 0);
	}
}
