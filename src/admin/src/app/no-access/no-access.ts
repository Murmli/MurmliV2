import { Component, inject, input } from "@angular/core";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { Session } from "../session/session";
import { CopyText } from "../shared/copy-text/copy-text";
import { Message } from "../shared/message/message";

@Component({
	imports: [CopyText, HlmButtonImports, Message],
	selector: "app-no-access",
	templateUrl: "./no-access.html",
})
export class NoAccess {
	readonly accountId = input.required<string>();
	protected readonly session = inject(Session);
}
