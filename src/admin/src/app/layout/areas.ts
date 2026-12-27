import {
	lucideChartColumn,
	lucideCircleDollarSign,
	lucideCoins,
	lucideCpu,
	lucideKeyRound,
	lucideLayoutDashboard,
	lucideSlidersHorizontal,
} from "@ng-icons/lucide";

interface Page {
	readonly path: string;
	readonly label: string;
	readonly icon: string;
}

interface Area {
	/** Missing for the start page, which belongs to no area. */
	readonly label?: string;
	readonly pages: readonly Page[];
}

/** In the order of the sidebar. The breadcrumbs read the same list. */
export const areas: readonly Area[] = [
	{ pages: [{ path: "/", label: "Übersicht", icon: lucideLayoutDashboard }] },
	{
		label: "Abo & Credits",
		pages: [
			{
				path: "/einstellungen",
				label: "Einstellungen",
				icon: lucideSlidersHorizontal,
			},
			{ path: "/credits", label: "Credits", icon: lucideCoins },
		],
	},
	{
		label: "KI",
		pages: [
			{ path: "/ki-verbrauch", label: "Verbrauch", icon: lucideChartColumn },
			{ path: "/ki-preise", label: "Preise", icon: lucideCircleDollarSign },
			{ path: "/ki-modelle", label: "Modelle", icon: lucideCpu },
			{ path: "/ki-schluessel", label: "Schlüssel", icon: lucideKeyRound },
		],
	},
];
