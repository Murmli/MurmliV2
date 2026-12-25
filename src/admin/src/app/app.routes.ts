import type { Routes } from "@angular/router";
import { NotFound } from "./not-found/not-found";
import { Start } from "./start/start";

export const routes: Routes = [
	{ path: "", component: Start, title: "Murmli Admin" },
	{
		path: "**",
		component: NotFound,
		title: "Seite nicht gefunden – Murmli Admin",
	},
];
