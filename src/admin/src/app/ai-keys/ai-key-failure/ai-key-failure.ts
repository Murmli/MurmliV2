import { Component, computed, inject, input } from "@angular/core";
import { Message } from "../../shared/message/message";
import { scrollIntoViewOnceRendered } from "../../shared/scroll-into-view";
import { AiKeyStore, type AiKeyFailure as Failure } from "../ai-key-store";

@Component({
	host: { class: "block empty:hidden" },
	imports: [Message],
	selector: "app-ai-key-failure",
	templateUrl: "./ai-key-failure.html",
})
export class AiKeyFailure {
	readonly failure = input.required<Failure>();
	private readonly store = inject(AiKeyStore);
	/** Null once a later reload has shown whether the change was stored. */
	protected readonly current = computed(() =>
		this.store.settle(this.failure()),
	);

	constructor() {
		// The button of a key further down can leave the message above the visible area
		scrollIntoViewOnceRendered();
	}
}
