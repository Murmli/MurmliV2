import {
	Component,
	computed,
	type ElementRef,
	inject,
	viewChild,
} from "@angular/core";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { describeSeconds } from "../../shared/duration";
import { replaceLostFocusAfter } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { MinimumVersionCard } from "../minimum-version-card/minimum-version-card";
import { MinimumVersionStore } from "../minimum-version-store";

@Component({
	imports: [HlmButtonImports, Message, MinimumVersionCard, ProgressMessage],
	providers: [MinimumVersionStore],
	selector: "app-minimum-versions",
	templateUrl: "./minimum-versions.html",
})
export class MinimumVersions {
	protected readonly store = inject(MinimumVersionStore);
	protected readonly page = computed(() => {
		if (!this.store.list.hasValue()) {
			return null;
		}
		const { appliesWithinSeconds, platforms } = this.store.list.value();
		return { appliesWithin: describeSeconds(appliesWithinSeconds), platforms };
	});
	private readonly heading =
		viewChild.required<ElementRef<HTMLElement>>("heading");

	constructor() {
		replaceLostFocusAfter(
			() => this.store.list.error() !== undefined,
			this.heading,
		);
		replaceLostFocusAfter(this.store.isOutdated, this.heading);
	}
}
