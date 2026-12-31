import {
	Component,
	computed,
	type ElementRef,
	input,
	linkedSignal,
	viewChild,
} from "@angular/core";
import { FormField, FormRoot, form, validate } from "@angular/forms/signals";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmLabelImports } from "@spartan-ng/helm/label";
import { DateField } from "../date-field";
import { replaceLostFocusAfter } from "../lost-focus";
import { Message } from "../message/message";
import { createPeriod, isPeriodAllowed, type Period } from "../period";
import { ProgressMessage } from "../progress-message/progress-message";

/** Any store with withPeriodReport. */
interface PeriodSource {
	readonly period: () => Period | null;
	readonly today: () => string | null;
	readonly isAddressRefused: () => boolean;
	readonly isTodayLoading: () => boolean;
	readonly hasTodayFailed: () => boolean;
	readonly hasFailed: () => boolean;
	show(period: Period): Promise<void>;
	retry(): void;
}

@Component({
	host: { class: "block" },
	imports: [
		DateField,
		FormField,
		FormRoot,
		HlmButtonImports,
		HlmLabelImports,
		Message,
		ProgressMessage,
	],
	selector: "app-period-choice",
	templateUrl: "./period-choice.html",
})
export class PeriodChoice {
	readonly source = input.required<PeriodSource>();
	protected readonly dayCounts = [7, 30, 90];
	private readonly entry = linkedSignal<Period>(() => {
		const { from, to } = this.source().period() ?? { from: "", to: "" };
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
				action: (field) => this.source().show(field().value()),
				onInvalid: () => {
					this.isEntryRefused.set(true);
					this.periodForm().focusBoundControl();
				},
			},
		},
	);
	protected readonly isRefused = computed(
		() => this.isEntryRefused() || this.source().isAddressRefused(),
	);
	private readonly firstQuickChoice =
		viewChild<ElementRef<HTMLElement>>("quickChoice");

	constructor() {
		replaceLostFocusAfter(
			() => this.source().hasTodayFailed(),
			this.firstQuickChoice,
		);
	}

	protected isShown(dayCount: number): boolean {
		const today = this.source().today();
		const shown = this.source().period();
		return (
			today !== null &&
			shown?.to === today &&
			shown.from === createPeriod(today, dayCount).from
		);
	}

	protected showLastDays(dayCount: number): void {
		const today = this.source().today();
		if (today !== null) {
			const period = createPeriod(today, dayCount);
			// Navigating to the same address changes nothing, a changed entry would stay
			this.entry.set(period);
			void this.source().show(period);
		}
	}
}
