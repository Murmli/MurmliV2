import { Component, input, linkedSignal } from "@angular/core";
import { NgIcon, provideIcons } from "@ng-icons/core";
import { lucideCopy } from "@ng-icons/lucide";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { Message } from "../message/message";

@Component({
	imports: [HlmButtonImports, Message, NgIcon],
	providers: [provideIcons({ lucideCopy })],
	selector: "app-copy-text",
	templateUrl: "./copy-text.html",
})
export class CopyText {
	readonly name = input.required<string>();
	readonly text = input.required<string>();
	protected readonly status = linkedSignal<string, "copied" | "failed" | null>({
		source: this.text,
		computation: () => null,
	});

	protected async copy(): Promise<void> {
		try {
			await navigator.clipboard.writeText(this.text());
			this.status.set("copied");
		} catch {
			this.status.set("failed");
		}
	}
}
