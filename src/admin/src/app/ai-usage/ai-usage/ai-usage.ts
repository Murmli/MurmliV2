import { DatePipe } from "@angular/common";
import {
	Component,
	computed,
	type ElementRef,
	inject,
	linkedSignal,
	signal,
	viewChild,
} from "@angular/core";
import { FormField, FormRoot, form, validate } from "@angular/forms/signals";
import { RouterLink } from "@angular/router";
import { NgIcon, provideIcons } from "@ng-icons/core";
import { lucideChevronRight, lucideTriangleAlert } from "@ng-icons/lucide";
import { HlmBadgeImports } from "@spartan-ng/helm/badge";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { HlmLabelImports } from "@spartan-ng/helm/label";
import { HlmTableImports } from "@spartan-ng/helm/table";
import { describeAction } from "../../shared/ai-action-text";
import { DateField } from "../../shared/date-field";
import { DayChart } from "../../shared/day-chart/day-chart";
import { replaceLostFocusAfter } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { ScrollRegion } from "../../shared/scroll-region";
import { describeCost } from "../ai-cost";
import type { AiUsageSum } from "../ai-usage-report";
import { AiUsageStore } from "../ai-usage-store";
import { createPeriod, isPeriodAllowed, type Period } from "../period";

type Measure = "answers" | "inputTokens" | "outputTokens" | "cost";

const countFormat = new Intl.NumberFormat("de-DE");

@Component({
	imports: [
		DateField,
		DatePipe,
		DayChart,
		FormField,
		FormRoot,
		HlmBadgeImports,
		HlmButtonImports,
		HlmCardImports,
		HlmLabelImports,
		HlmTableImports,
		Message,
		NgIcon,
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
	protected readonly dayCounts = [7, 30, 90];
	protected readonly measures: readonly Measure[] = [
		"answers",
		"inputTokens",
		"outputTokens",
		"cost",
	];
	private readonly entry = linkedSignal<Period>(() => {
		const { from, to } = this.store.period() ?? { from: "", to: "" };
		return { from, to };
	});
	// Ends with the next change, so nobody is corrected after the first of two dates
	private readonly isEntryRefused = linkedSignal({
		source: this.entry,
		computation: () => false,
	});
	protected readonly periodForm = form(
		this.entry,
		(path) =>
			validate(path, ({ value }) =>
				isPeriodAllowed(value()) ? undefined : { kind: "period" },
			),
		{
			submission: {
				action: (field) => this.store.show(field().value()),
				onInvalid: () => {
					this.isEntryRefused.set(true);
					this.periodForm().focusBoundControl();
				},
			},
		},
	);
	protected readonly isRefused = computed(
		() => this.isEntryRefused() || this.store.isAddressRefused(),
	);
	protected readonly measureForm = form(signal<Measure>("answers"));
	protected readonly chartValues = computed(() => {
		const measure = this.measureForm().value();
		return (
			this.store.usage()?.days.map(({ day, sum }) => ({
				day,
				value: sum[measure],
				isComplete: measure !== "cost" || sum.isCostComplete,
			})) ?? []
		);
	});
	protected readonly describeChartValue = computed(() =>
		this.measureForm().value() === "cost" ? describeCost : describeCount,
	);
	private readonly firstQuickChoice =
		viewChild<ElementRef<HTMLElement>>("quickChoice");

	constructor() {
		replaceLostFocusAfter(this.store.hasTodayFailed, this.firstQuickChoice);
	}

	protected describe(sum: AiUsageSum, measure: Measure): string {
		return measure === "cost"
			? describeCost(sum.cost, sum.isCostComplete)
			: describeCount(sum[measure]);
	}

	protected isShown(dayCount: number): boolean {
		const today = this.store.today();
		const shown = this.store.period();
		return (
			today !== null &&
			shown?.to === today &&
			shown.from === createPeriod(today, dayCount).from
		);
	}

	protected showLastDays(dayCount: number): void {
		const today = this.store.today();
		if (today !== null) {
			const period = createPeriod(today, dayCount);
			// Navigating to the same address changes nothing, a changed entry would stay
			this.entry.set(period);
			void this.store.show(period);
		}
	}
}

function describeCount(count: number | null): string {
	return countFormat.format(count ?? 0);
}
