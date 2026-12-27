import {
	afterNextRender,
	Component,
	computed,
	ElementRef,
	inject,
	input,
} from "@angular/core";
import { Message } from "../../shared/message/message";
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
	protected readonly current = computed(() => {
		const failure = this.failure();
		if (this.store.isOutdated()) {
			return failure;
		}
		if (failure === "outcome-unknown") {
			return null;
		}
		return failure === "conflict-not-loaded" ? "conflict" : failure;
	});

	constructor() {
		const { nativeElement } = inject<ElementRef<HTMLElement>>(ElementRef);
		// The button of a key further down can leave the message above the visible area
		afterNextRender(() => nativeElement.scrollIntoView({ block: "nearest" }));
	}
}
