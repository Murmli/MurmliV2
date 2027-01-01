import {
	Component,
	computed,
	type ElementRef,
	inject,
	viewChild,
} from "@angular/core";
import { RouterLink } from "@angular/router";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { HlmLabelImports } from "@spartan-ng/helm/label";
import { ChangeEntry } from "../../shared/change-entry/change-entry";
import { replaceLostFocusAfter } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { ChangeLogStore } from "../change-log-store";
import {
	areas,
	describeArea,
	describeLoggedChange,
} from "../logged-change-text";

@Component({
	imports: [
		ChangeEntry,
		HlmButtonImports,
		HlmCardImports,
		HlmLabelImports,
		Message,
		ProgressMessage,
		RouterLink,
	],
	providers: [ChangeLogStore],
	selector: "app-change-log",
	templateUrl: "./change-log.html",
})
export class ChangeLog {
	protected readonly store = inject(ChangeLogStore);
	protected readonly areas = areas;
	protected readonly describeArea = describeArea;
	protected readonly entries = computed(() =>
		this.store.entries()?.map((change) => ({
			...change,
			...describeLoggedChange(change),
		})),
	);
	protected readonly isFiltered = computed(
		() => this.store.area() !== null || this.store.personId() !== null,
	);
	private readonly list = viewChild<ElementRef<HTMLElement>>("list");
	private readonly personChoice =
		viewChild.required<ElementRef<HTMLElement>>("personChoice");

	constructor() {
		replaceLostFocusAfter(this.store.hasFailed, this.list);
		// The button is gone once there are no older ones
		replaceLostFocusAfter(this.store.hasOlder, this.list);
		replaceLostFocusAfter(this.store.havePersonsFailed, this.personChoice);
	}
}
