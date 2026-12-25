import { DatePipe, DecimalPipe } from "@angular/common";
import { HttpErrorResponse, httpResource } from "@angular/common/http";
import {
	Component,
	computed,
	inject,
	linkedSignal,
	signal,
} from "@angular/core";
import { toSignal } from "@angular/core/rxjs-interop";
import { FormField, FormRoot, form, validate } from "@angular/forms/signals";
import { ActivatedRoute, Router } from "@angular/router";
import { CONFIGURATION } from "../configuration";
import { DayChart } from "../shared/day-chart";
import { ScrollRegion } from "../shared/scroll-region";
import { describeAction } from "./ai-action-text";
import type { AiUsageReport, AiUsageSum } from "./ai-usage-report";
import { DateField } from "./date-field";
import { createPeriod, isPeriodAllowed, type Period } from "./period";

@Component({
	imports: [
		DateField,
		DatePipe,
		DayChart,
		DecimalPipe,
		FormField,
		FormRoot,
		ScrollRegion,
	],
	selector: "app-ai-usage",
	templateUrl: "./ai-usage.html",
})
export class AiUsage {
	protected readonly describeAction = describeAction;
	protected readonly dayCounts = [7, 30, 90];
	protected readonly measures = [
		"answers",
		"inputTokens",
		"outputTokens",
	] as const;
	private readonly router = inject(Router);
	private readonly route = inject(ActivatedRoute);
	private readonly address = toSignal(this.route.queryParamMap, {
		requireSync: true,
	});
	private readonly addressPeriod = computed<Period | null>(() => {
		const from = this.address().get("von");
		const to = this.address().get("bis");
		return from === null && to === null
			? null
			: { from: from ?? "", to: to ?? "" };
	});
	private readonly url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/ai/usage`;
	// Loaded for every address, only this answer tells which day is today in Germany
	protected readonly defaultReport = httpResource<AiUsageReport>(
		() => this.url,
	);
	private readonly addressReport = httpResource<AiUsageReport>(() => {
		const period = this.addressPeriod();
		return period && isPeriodAllowed(period)
			? { url: this.url, params: { ...period } }
			: undefined;
	});
	protected readonly report = computed(() =>
		this.addressPeriod() ? this.addressReport : this.defaultReport,
	);
	protected readonly usage = computed(() => {
		const report = this.report();
		return report.hasValue() ? report.value() : null;
	});
	protected readonly today = computed(() =>
		this.defaultReport.hasValue() ? this.defaultReport.value().to : null,
	);
	protected readonly period = computed(
		() => this.addressPeriod() ?? this.usage(),
	);
	private readonly entry = linkedSignal<Period>(() => {
		const { from, to } = this.period() ?? { from: "", to: "" };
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
				action: (field) => this.show(field().value()),
				onInvalid: () => {
					this.isEntryRefused.set(true);
					this.periodForm().focusBoundControl();
				},
			},
		},
	);
	private readonly isAddressRefused = computed(() => {
		const period = this.addressPeriod();
		const error = this.addressReport.error();
		return (
			period !== null &&
			(!isPeriodAllowed(period) ||
				(error instanceof HttpErrorResponse && error.status === 400))
		);
	});
	protected readonly isRefused = computed(
		() => this.isEntryRefused() || this.isAddressRefused(),
	);
	protected readonly hasFailed = computed(
		() => this.report().error() !== undefined && !this.isAddressRefused(),
	);
	protected readonly measureForm = form(signal<keyof AiUsageSum>("answers"));
	protected readonly chartValues = computed(
		() =>
			this.usage()?.days.map(({ day, sum }) => ({
				day,
				value: sum[this.measureForm().value()],
			})) ?? [],
	);

	protected showLastDays(dayCount: number): void {
		const today = this.today();
		if (today !== null) {
			const period = createPeriod(today, dayCount);
			// Navigating to the same address changes nothing, a changed entry would stay
			this.entry.set(period);
			void this.show(period);
		}
	}

	protected retry(): void {
		for (const report of [this.defaultReport, this.addressReport]) {
			if (report.error()) {
				report.reload();
			}
		}
	}

	private async show({ from, to }: Period): Promise<undefined> {
		await this.router.navigate([], {
			relativeTo: this.route,
			queryParams: { von: from, bis: to },
		});
	}
}
