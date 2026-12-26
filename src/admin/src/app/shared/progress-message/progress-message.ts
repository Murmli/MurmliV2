import { Component } from "@angular/core";

@Component({
	host: {
		class: "flex items-center gap-2 text-sm text-muted-foreground",
		role: "status",
	},
	selector: "app-progress-message",
	templateUrl: "./progress-message.html",
})
export class ProgressMessage {}
