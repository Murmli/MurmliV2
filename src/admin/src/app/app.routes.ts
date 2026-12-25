import type { Routes } from "@angular/router";
import { AiUsage } from "./ai-usage/ai-usage";
import { NotFound } from "./not-found/not-found";
import { Settings } from "./settings/settings";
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
		path: "**",
		component: NotFound,
		title: "Seite nicht gefunden – Murmli Admin",
	},
];
