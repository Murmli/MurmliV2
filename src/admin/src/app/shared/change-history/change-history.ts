import { DatePipe } from "@angular/common";
import { httpResource } from "@angular/common/http";
import {
	Component,
	computed,
	type ElementRef,
	input,
	signal,
	viewChild,
} from "@angular/core";
import { NgIcon, provideIcons } from "@ng-icons/core";
import { lucideArrowRight } from "@ng-icons/lucide";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { replaceLostFocusAfter } from "../lost-focus";
import { Message } from "../message/message";
import { ProgressMessage } from "../progress-message/progress-message";

export interface Change<Value> {
	readonly action?: string;
	readonly reason?: string;
	readonly oldValue?: Value | null;
	readonly newValue?: Value | null;
	readonly changedAt: number;
	readonly changedBy: string | null;
}

/** Loads as soon as it exists, the button that opens it belongs to the page. */
@Component({
	host: { class: "block" },
	imports: [DatePipe, HlmButtonImports, Message, NgIcon, ProgressMessage],
	providers: [provideIcons({ lucideArrowRight })],
	selector: "app-change-history",
	templateUrl: "./change-history.html",
})
export class ChangeHistory<Value> {
	/** The changes, the newest first, or the address of an endpoint that answers with them. */
	readonly source = input.required<string | readonly Change<Value>[]>();
	/** Null where nothing was stored. Without it the history shows no values, the action then says what happened. */
	readonly describeValue = input<(value: Value | null) => string>();
	// HttpResource.reload() does nothing while an older answer is still on its way
	private readonly reloads = signal(0);
	protected readonly history = httpResource<{
		readonly changes: readonly Change<Value>[];
	}>(() => {
		this.reloads();
		const source = this.source();
		return typeof source === "string" ? source : undefined;
	});
	protected readonly changes = computed(() => {
		const source = this.source();
		if (typeof source !== "string") {
			return source;
		}
		return this.history.hasValue() ? this.history.value().changes : null;
	});
	private readonly list = viewChild<ElementRef<HTMLElement>>("list");

	constructor() {
		replaceLostFocusAfter(() => this.history.error() !== undefined, this.list);
	}

	reload(): void {
		this.reloads.update((count) => count + 1);
	}
}
