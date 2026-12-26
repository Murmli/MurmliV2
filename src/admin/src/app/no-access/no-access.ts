import { Component, inject, input } from "@angular/core";
import { Session } from "../session/session";
import { CopyText } from "../shared/copy-text/copy-text";

@Component({
	imports: [CopyText],
	selector: "app-no-access",
	templateUrl: "./no-access.html",
})
export class NoAccess {
	readonly accountId = input.required<string>();
	protected readonly session = inject(Session);
}
