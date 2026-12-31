import { DatePipe } from "@angular/common";
import {
	Component,
	computed,
	type ElementRef,
	inject,
	signal,
	viewChild,
} from "@angular/core";
import { FormField, form } from "@angular/forms/signals";
import { RouterLink } from "@angular/router";
import { NgIcon, provideIcons } from "@ng-icons/core";
import { lucideChevronRight, lucideTriangleAlert } from "@ng-icons/lucide";
import { HlmBadgeImports } from "@spartan-ng/helm/badge";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { HlmTableImports } from "@spartan-ng/helm/table";
import { describeAction } from "../../shared/ai-action-text";
import { DayChart } from "../../shared/day-chart/day-chart";
import { replaceLostFocusAfter } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { PeriodChoice } from "../../shared/period-choice/period-choice";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { ScrollRegion } from "../../shared/scroll-region";
import { describeCost } from "../ai-cost";
import type { AiUsageSum } from "../ai-usage-report";
import { AiUsageStore } from "../ai-usage-store";

type Measure = "answers" | "inputTokens" | "outputTokens" | "cost";

const countFormat = new Intl.NumberFormat("de-DE");

@Component({
	imports: [
		DatePipe,
		DayChart,
		FormField,
		HlmBadgeImports,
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
	providers: [
		AiUsageStore,
		provideIcons({ lucideChevronRight, lucideTriangleAlert }),
	],
	selector: "app-ai-usage",
	templateUrl: "./ai-usage.html",
})
export class AiUsage {
	protected readonly store = inject(AiUsageStore);
	protected readonly describeAction = describeAction;
	protected readonly describeCost = describeCost;
	protected readonly measures: readonly Measure[] = [
		"answers",
		"inputTokens",
		"outputTokens",
		"cost",
	];
	protected readonly measureForm = form(signal<Measure>("answers"));
	protected readonly chartValues = computed(() => {
		const measure = this.measureForm().value();
		return (
			this.store.report()?.days.map(({ day, sum }) => ({
				day,
				value: sum[measure],
				isComplete: measure !== "cost" || sum.isCostComplete,
			})) ?? []
		);
	});
	protected readonly describeChartValue = computed(() =>
		this.measureForm().value() === "cost" ? describeCost : describeCount,
	);
	private readonly heading =
		viewChild.required<ElementRef<HTMLElement>>("heading");

	constructor() {
		replaceLostFocusAfter(this.store.hasFailed, this.heading);
	}

	protected describe(sum: AiUsageSum, measure: Measure): string {
		return measure === "cost"
			? describeCost(sum.cost, sum.isCostComplete)
			: describeCount(sum[measure]);
	}
}

function describeCount(count: number | null): string {
	return countFormat.format(count ?? 0);
}
