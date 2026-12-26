import { DatePipe, DecimalPipe } from "@angular/common";
import {
	Component,
	computed,
	type ElementRef,
	inject,
	viewChild,
} from "@angular/core";
import { RouterLink } from "@angular/router";
import { NgIcon, provideIcons } from "@ng-icons/core";
import { lucideArrowRight, lucideTriangleAlert } from "@ng-icons/lucide";
import { HlmBadgeImports } from "@spartan-ng/helm/badge";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { DayChart } from "../../shared/day-chart/day-chart";
import { replaceLostFocusAfter } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { describeCost } from "../ai-cost";
import { AiUsageSummaryStore } from "../ai-usage-summary-store";
import { findMissingPrices } from "../missing-prices";

@Component({
	host: { class: "contents" },
	imports: [
		DatePipe,
		DayChart,
		DecimalPipe,
		HlmBadgeImports,
		HlmButtonImports,
		HlmCardImports,
		Message,
		NgIcon,
		ProgressMessage,
		RouterLink,
	],
	providers: [
		AiUsageSummaryStore,
		provideIcons({ lucideArrowRight, lucideTriangleAlert }),
	],
	selector: "app-ai-usage-summary",
	templateUrl: "./ai-usage-summary.html",
})
export class AiUsageSummary {
	protected readonly store = inject(AiUsageSummaryStore);
	protected readonly describeCost = describeCost;
	protected readonly summary = computed(() => {
		if (!this.store.report.hasValue()) {
			return null;
		}
		const { from, to, total, days } = this.store.report.value();
		return {
			from,
			to,
			total,
			dayCount: days.length,
			// Without a period in the request the report ends today
			today: days[days.length - 1].sum,
			missingPrices: findMissingPrices(days),
			costs: days.map(({ day, sum }) => ({
				day,
				value: sum.cost,
				isComplete: sum.isCostComplete,
			})),
		};
	});
	private readonly costLink = viewChild<ElementRef<HTMLElement>>("costLink");

	constructor() {
		replaceLostFocusAfter(
			() => this.store.report.error() !== undefined,
			this.costLink,
		);
	}
}
