import type { Routes } from "@angular/router";
import { AiKeys } from "./ai-keys/ai-keys/ai-keys";
import { AiModelPrices } from "./ai-model-prices/ai-model-prices/ai-model-prices";
import { AiModels } from "./ai-models/ai-models/ai-models";
import { AiPause } from "./ai-pause/ai-pause/ai-pause";
import { AiUsage } from "./ai-usage/ai-usage/ai-usage";
import { ChangeLog } from "./change-log/change-log/change-log";
import { MinimumVersions } from "./minimum-versions/minimum-versions/minimum-versions";
import { NotFound } from "./not-found/not-found";
import { Settings } from "./settings/settings/settings";
import type { SettingPage } from "./shared/setting-text";
import { Start } from "./start/start";
import { AccountAiUsage } from "./users/account-ai-usage/account-ai-usage";
import { AccountCredits } from "./users/account-credits/account-credits";
import { hasAccountId } from "./users/account-id";
import { AccountLocks } from "./users/account-locks/account-locks";
import { AccountPage } from "./users/account-page/account-page";
import { AccountRole } from "./users/account-role/account-role";
import { AccountSearch } from "./users/account-search/account-search";
import { AccountSubscriptions } from "./users/account-subscriptions/account-subscriptions";
import { Users } from "./users/users/users";

export const routes: Routes = [
	{ path: "", component: Start, title: "Übersicht" },
	{
		path: "mindestversion",
		component: MinimumVersions,
		title: "Mindestversion",
	},
	{ path: "protokoll", component: ChangeLog, title: "Protokoll" },
	{
		path: "credits-preise",
		component: Settings,
		title: "Credits & Preise",
		data: { page: "/credits-preise" satisfies SettingPage },
	},
	{
		path: "abo-teilen",
		component: Settings,
		title: "Abo & Teilen",
		data: { page: "/abo-teilen" satisfies SettingPage },
	},
	{
		path: "technik",
		component: Settings,
		title: "Technik",
		data: { page: "/technik" satisfies SettingPage },
	},
	{ path: "ki-verbrauch", component: AiUsage, title: "Verbrauch der KI" },
	{ path: "ki-preise", component: AiModelPrices, title: "KI-Preise" },
	{ path: "ki-modelle", component: AiModels, title: "KI-Modelle" },
	{ path: "ki-schluessel", component: AiKeys, title: "KI-Schlüssel" },
	{ path: "ki-pause", component: AiPause, title: "KI-Pause" },
	{
		path: "user",
		component: Users,
		title: "User",
		children: [
			{ path: "", component: AccountSearch },
			{
				path: ":accountId",
				component: AccountPage,
				title: "Konto",
				canMatch: [hasAccountId],
				children: [
					{ path: "abo", component: AccountSubscriptions, title: "Abo" },
					{
						path: "credits",
						component: AccountCredits,
						title: "Credits",
						canDeactivate: [
							// Null when the page is already gone, such as with the end of the session
							(page: AccountCredits | null) => page?.confirmLeave() ?? true,
						],
					},
					{
						path: "ki-nutzung",
						component: AccountAiUsage,
						title: "KI-Nutzung",
					},
					{ path: "rolle", component: AccountRole, title: "Rolle" },
					{ path: "sperren", component: AccountLocks, title: "Sperren" },
				],
			},
		],
	},
	{ path: "**", component: NotFound, title: "Seite nicht gefunden" },
];
