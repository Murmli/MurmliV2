import { DatePipe, DecimalPipe } from "@angular/common";
import { Component, computed, input, signal } from "@angular/core";

export interface DayValue {
	/** As yyyy-MM-dd. */
	readonly day: string;
	readonly value: number;
}

@Component({
	host: { class: "block" },
	imports: [DatePipe, DecimalPipe],
	selector: "app-day-chart",
	templateUrl: "./day-chart.html",
})
export class DayChart {
	/** What the values count. */
	readonly label = input.required<string>();
	/** Every day of the period, at least one. */
	readonly values = input.required<readonly DayValue[]>();
	protected readonly maximum = computed(() =>
		Math.max(...this.values().map(({ value }) => value)),
	);
	protected readonly bars = computed(() =>
		this.values().map(({ day, value }) => ({
			day,
			// Below one percent a bar would be invisible and look like no usage
			height: value === 0 ? 0 : Math.max((value / this.maximum()) * 100, 1),
		})),
	);
	private readonly selectedDay = signal<string | null>(null);
	protected readonly selectedIndex = computed(() => {
		const index = this.values().findIndex(
			({ day }) => day === this.selectedDay(),
		);
		return index === -1 ? this.values().length - 1 : index;
	});
	protected readonly selected = computed(
		() => this.values()[this.selectedIndex()],
	);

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
