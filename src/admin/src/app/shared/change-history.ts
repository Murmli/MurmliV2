import { DatePipe } from "@angular/common";
import { httpResource } from "@angular/common/http";
import { Component, input, signal } from "@angular/core";

interface Change {
	readonly oldValue: string | null;
	readonly newValue: string;
	readonly changedAt: number;
	readonly changedBy: string | null;
}

@Component({
	host: { class: "contents" },
	imports: [DatePipe],
	selector: "app-change-history",
	templateUrl: "./change-history.html",
})
export class ChangeHistory {
	readonly url = input.required<string>();
	readonly subject = input.required<string>();
	/** Null where nothing was stored. */
	readonly describeValue = input.required<(value: string | null) => string>();
	protected readonly isOpen = signal(false);
	// HttpResource.reload() does nothing while an older answer is still on its way
	private readonly reloads = signal(0);
	protected readonly history = httpResource<{
		readonly changes: readonly Change[];
	}>(() => {
		this.reloads();
		return this.isOpen() ? this.url() : undefined;
	});

	reload(): void {
		this.reloads.update((count) => count + 1);
	}
}
