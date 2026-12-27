import type { Routes } from "@angular/router";
import { AiKeys } from "./ai-keys/ai-keys/ai-keys";
import { AiModelPrices } from "./ai-model-prices/ai-model-prices/ai-model-prices";
import { AiModels } from "./ai-models/ai-models/ai-models";
import { AiUsage } from "./ai-usage/ai-usage/ai-usage";
import { AccountCredits } from "./credit-corrections/account-credits/account-credits";
import { isAccountId } from "./credit-corrections/account-id";
import { AccountSearch } from "./credit-corrections/account-search/account-search";
import { CreditCorrections } from "./credit-corrections/credit-corrections/credit-corrections";
import { NotFound } from "./not-found/not-found";
import { Settings } from "./settings/settings/settings";
import { Start } from "./start/start";

export const routes: Routes = [
	{ path: "", component: Start, title: "Übersicht" },
	{ path: "einstellungen", component: Settings, title: "Einstellungen" },
	{ path: "ki-verbrauch", component: AiUsage, title: "Verbrauch der KI" },
	{ path: "ki-preise", component: AiModelPrices, title: "KI-Preise" },
	{ path: "ki-modelle", component: AiModels, title: "KI-Modelle" },
	{ path: "ki-schluessel", component: AiKeys, title: "KI-Schlüssel" },
	{
		path: "credits",
		component: CreditCorrections,
		title: "Credits korrigieren",
		children: [
			{ path: "", component: AccountSearch },
			{
				path: ":accountId",
				component: AccountCredits,
				canMatch: [isAccountId],
			},
		],
	},
	{ path: "**", component: NotFound, title: "Seite nicht gefunden" },
];
