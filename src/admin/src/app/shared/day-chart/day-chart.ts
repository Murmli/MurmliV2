import { DatePipe } from "@angular/common";
import { Component, computed, input, signal } from "@angular/core";

export interface DayValue {
	/** As yyyy-MM-dd. */
	readonly day: string;
	/** Null where it is unknown, which is more than 0. */
	readonly value: number | null;
	/** False where the value leaves something out. */
	readonly isComplete: boolean;
}

@Component({
	host: { class: "block" },
	imports: [DatePipe],
	selector: "app-day-chart",
	templateUrl: "./day-chart.html",
})
export class DayChart {
	/** What the values count. */
	readonly label = input.required<string>();
	/** Every day of the period, at least one. */
	readonly values = input.required<readonly DayValue[]>();
	readonly describeValue =
		input.required<(value: number | null, isComplete: boolean) => string>();
	protected readonly isComplete = computed(() =>
		this.values().every(({ isComplete }) => isComplete),
	);
	private readonly maximum = computed(() =>
		Math.max(...this.values().map(({ value }) => value ?? 0)),
	);
	protected readonly maximumText = computed(() => {
		const isUnknown =
			this.maximum() === 0 && this.values().some(({ value }) => value === null);
		return this.describeValue()(
			isUnknown ? null : this.maximum(),
			this.isComplete(),
		);
	});
	protected readonly bars = computed(() =>
		this.values().map(({ day, value, isComplete }) => ({
			day,
			isComplete,
			// Below one percent a bar would be invisible and look like no usage
			height: value ? Math.max((value / this.maximum()) * 100, 1) : 0,
		})),
	);
	protected readonly gridLines = computed(() =>
		[0, 25, 50, 75, 100]
			.map((height) => `M0 ${height}H${this.values().length}`)
			.join(""),
	);
	private readonly selectedDay = signal<string | null>(null);
	protected readonly selectedIndex = computed(() => {
		const index = this.values().findIndex(
			({ day }) => day === this.selectedDay(),
		);
		return index === -1 ? this.values().length - 1 : index;
	});
	protected readonly selected = computed(() => {
		const { day, value, isComplete } = this.values()[this.selectedIndex()];
		return { day, text: this.describeValue()(value, isComplete) };
	});

	protected select(index: number): void {
		this.selectedDay.set(this.values()[index].day);
	}

	protected selectAt({ clientX, currentTarget }: PointerEvent): void {
		const { left, width } = (currentTarget as Element).getBoundingClientRect();
		const dayCount = this.values().length;
		const index = Math.floor(((clientX - left) / width) * dayCount);
		// A touch keeps its target after it has left the chart
		this.select(Math.min(Math.max(index, 0), dayCount - 1));
	}
}
