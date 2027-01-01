import { DatePipe } from "@angular/common";
import { Component, input } from "@angular/core";
import { NgIcon, provideIcons } from "@ng-icons/core";
import { lucideArrowRight } from "@ng-icons/lucide";

export interface ChangeText {
	readonly changedAt: number;
	/** Null once the account is deleted. */
	readonly changedBy: string | null;
	readonly action?: string;
	readonly reason?: string;
	/** Missing when the action says what happened. */
	readonly values?: { readonly old: string; readonly new: string };
}

@Component({
	host: { class: "flex flex-wrap items-baseline gap-x-6 gap-y-1 py-2.5" },
	imports: [DatePipe, NgIcon],
	providers: [provideIcons({ lucideArrowRight })],
	selector: "li[appChangeEntry]",
	templateUrl: "./change-entry.html",
})
export class ChangeEntry {
	readonly change = input.required<ChangeText>();
}
