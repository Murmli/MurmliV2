import {
	lucideChartColumn,
	lucideCircleDollarSign,
	lucideCirclePause,
	lucideCoins,
	lucideCpu,
	lucideHistory,
	lucideKeyRound,
	lucideLayoutDashboard,
	lucideShare2,
	lucideSlidersHorizontal,
	lucideSmartphone,
	lucideUsers,
} from "@ng-icons/lucide";

interface Page {
	readonly path: string;
	readonly label: string;
	readonly icon: string;
}

interface Area {
	/** Missing for the pages that belong to no area. */
	readonly label?: string;
	readonly pages: readonly Page[];
}

/** Its pages show when the AI is paused, see `AiPauseNotice`. */
export const aiArea: Area = {
	label: "KI",
	pages: [
		{ path: "/ki-verbrauch", label: "Verbrauch", icon: lucideChartColumn },
		{ path: "/ki-preise", label: "Preise", icon: lucideCircleDollarSign },
		{ path: "/ki-modelle", label: "Modelle", icon: lucideCpu },
		{ path: "/ki-schluessel", label: "Schlüssel", icon: lucideKeyRound },
		{ path: "/ki-pause", label: "Pause", icon: lucideCirclePause },
	],
};

/** In the order of the sidebar. The breadcrumbs read the same list. */
export const areas: readonly Area[] = [
	{
		pages: [
			{ path: "/", label: "Übersicht", icon: lucideLayoutDashboard },
			{ path: "/user", label: "User", icon: lucideUsers },
			{
				path: "/mindestversion",
				label: "Mindestversion",
				icon: lucideSmartphone,
			},
			{ path: "/protokoll", label: "Protokoll", icon: lucideHistory },
		],
	},
	{
		label: "Abo & Credits",
		pages: [
			{ path: "/credits-preise", label: "Credits & Preise", icon: lucideCoins },
			{ path: "/abo-teilen", label: "Abo & Teilen", icon: lucideShare2 },
			{ path: "/technik", label: "Technik", icon: lucideSlidersHorizontal },
		],
	},
	aiArea,
];
