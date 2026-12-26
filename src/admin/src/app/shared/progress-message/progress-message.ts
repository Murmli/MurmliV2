import { Component } from "@angular/core";

@Component({
	host: {
		class: "flex items-center gap-3 text-ink-secondary",
		role: "status",
	},
	selector: "app-progress-message",
	templateUrl: "./progress-message.html",
})
export class ProgressMessage {}
