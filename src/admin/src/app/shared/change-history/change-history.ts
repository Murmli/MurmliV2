import { DatePipe } from "@angular/common";
import { httpResource } from "@angular/common/http";
import { Component, computed, input, model, signal } from "@angular/core";
import { ProgressMessage } from "../progress-message/progress-message";

export interface Change<Value> {
	readonly action?: string;
	readonly reason?: string;
	readonly oldValue?: Value | null;
	readonly newValue?: Value | null;
	readonly changedAt: number;
	readonly changedBy: string | null;
}

@Component({
	host: { class: "contents" },
	imports: [DatePipe, ProgressMessage],
	selector: "app-change-history",
	templateUrl: "./change-history.html",
})
export class ChangeHistory<Value> {
	/** The changes, the newest first, or the address of an endpoint that answers with them. */
	readonly source = input.required<string | readonly Change<Value>[]>();
	readonly subject = input.required<string>();
	/** Null where nothing was stored. Without it the history shows no values, the action then says what happened. */
	readonly describeValue = input<(value: Value | null) => string>();
	readonly isOpen = model(false);
	// HttpResource.reload() does nothing while an older answer is still on its way
	private readonly reloads = signal(0);
	protected readonly history = httpResource<{
		readonly changes: readonly Change<Value>[];
	}>(() => {
		this.reloads();
		const source = this.source();
		return this.isOpen() && typeof source === "string" ? source : undefined;
	});
	protected readonly changes = computed(() => {
		const source = this.source();
		if (typeof source !== "string") {
			return source;
		}
		return this.history.hasValue() ? this.history.value().changes : null;
	});

	reload(): void {
		this.reloads.update((count) => count + 1);
	}
}
