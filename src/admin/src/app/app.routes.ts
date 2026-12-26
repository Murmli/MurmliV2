import type { Routes } from "@angular/router";
import { AiModelPrices } from "./ai-model-prices/ai-model-prices/ai-model-prices";
import { AiUsage } from "./ai-usage/ai-usage/ai-usage";
import { CreditCorrections } from "./credit-corrections/credit-corrections/credit-corrections";
import { NotFound } from "./not-found/not-found";
import { Settings } from "./settings/settings/settings";
import { Start } from "./start/start";

export const routes: Routes = [
	{ path: "", component: Start },
	{ path: "einstellungen", component: Settings, title: "Einstellungen" },
	{ path: "ki-verbrauch", component: AiUsage, title: "Verbrauch der KI" },
	{ path: "ki-preise", component: AiModelPrices, title: "KI-Preise" },
	{
		path: "credits",
		component: CreditCorrections,
		title: "Credits korrigieren",
	},
	{ path: "**", component: NotFound, title: "Seite nicht gefunden" },
];
