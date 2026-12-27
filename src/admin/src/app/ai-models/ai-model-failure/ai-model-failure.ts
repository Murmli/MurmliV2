import { Component, computed, inject, input } from "@angular/core";
import { Message } from "../../shared/message/message";
import { scrollIntoViewOnceRendered } from "../../shared/scroll-into-view";
import type { AiModelChoice } from "../ai-model";
import {
	AiModelStore,
	type AiModelFailure as Failure,
} from "../ai-model-store";
import { describeModel } from "../ai-model-value";

@Component({
	host: { class: "block empty:hidden" },
	imports: [Message],
	selector: "app-ai-model-failure",
	templateUrl: "./ai-model-failure.html",
})
export class AiModelFailure {
	readonly failure = input.required<Failure>();
	/** The one the action has now. */
	readonly model = input.required<AiModelChoice | null>();
	protected readonly describeModel = describeModel;
	private readonly store = inject(AiModelStore);
	/** Null once a later reload has shown which model the action has. */
	protected readonly current = computed(() => {
		const failure = this.failure();
		if (this.store.isOutdated()) {
			return failure;
		}
		if (failure === "not-loaded" || failure === "outcome-unknown") {
			return null;
		}
		return failure === "conflict-not-loaded" ? "conflict" : failure;
	});

	constructor() {
		// The person can scroll away while the provider tests the model
		scrollIntoViewOnceRendered();
	}
}
