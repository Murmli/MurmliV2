export type Device = {
	label: string;
	slug: string;
	width: number;
	height: number;
	deviceScaleFactor: number;
	addonPixelRatio: number;
};

export const phoneDevices: readonly Device[] = [
	{
		label: "iPhone 13",
		slug: "iphone-13",
		width: 390,
		height: 844,
		deviceScaleFactor: 2,
		addonPixelRatio: 3,
	},
	{
		label: "Samsung Galaxy S20",
		slug: "samsung-galaxy-s20",
		width: 360,
		height: 800,
		deviceScaleFactor: 2,
		addonPixelRatio: 4,
	},
	{
		label: "iPhone SE",
		slug: "iphone-se",
		width: 375,
		height: 667,
		deviceScaleFactor: 2,
		addonPixelRatio: 2,
	},
];

export const noneViewport: Device = {
	label: "None",
	slug: "none",
	width: 1280,
	height: 800,
	deviceScaleFactor: 1,
	addonPixelRatio: 1,
};

export const themes = ["Light", "Dark"] as const;

export const languages = ["de", "en"] as const;
