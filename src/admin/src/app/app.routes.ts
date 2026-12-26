import type { Routes } from "@angular/router";
import { AiModelPrices } from "./ai-model-prices/ai-model-prices/ai-model-prices";
import { AiUsage } from "./ai-usage/ai-usage/ai-usage";
import { CreditCorrections } from "./credit-corrections/credit-corrections/credit-corrections";
import { NotFound } from "./not-found/not-found";
import { Settings } from "./settings/settings/settings";
import { Start } from "./start/start";

export const routes: Routes = [
	{ path: "", component: Start, title: "Murmli Admin" },
	{
		path: "einstellungen",
		component: Settings,
		title: "Einstellungen – Murmli Admin",
	},
	{
		path: "ki-verbrauch",
		component: AiUsage,
		title: "Verbrauch der KI – Murmli Admin",
	},
	{
		path: "ki-preise",
		component: AiModelPrices,
		title: "KI-Preise – Murmli Admin",
	},
	{
		path: "credits",
		component: CreditCorrections,
		title: "Credits korrigieren – Murmli Admin",
	},
	{
		path: "**",
		component: NotFound,
		title: "Seite nicht gefunden – Murmli Admin",
	},
];
