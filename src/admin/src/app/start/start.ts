import { Component } from "@angular/core";
import { AiUsageSummary } from "../ai-usage/ai-usage-summary/ai-usage-summary";
import { SettingSummary } from "../settings/setting-summary/setting-summary";

@Component({
	imports: [AiUsageSummary, SettingSummary],
	selector: "app-start",
	templateUrl: "./start.html",
})
export class Start {}
