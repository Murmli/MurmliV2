import { HttpTestingController } from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
import {
	apiOrigin,
	createAccessToken,
	provideBackend,
	tokenUrl,
} from "../../../testing/backend";
import {
	answer,
	click,
	findButton,
	findLink,
	readAlerts,
	readTexts,
	refuse,
	settle,
} from "../../../testing/page";
import type { Setting } from "../setting";
import { SettingSummary } from "./setting-summary";

describe("SettingSummary", () => {
	const settingsUrl = `${apiOrigin}/v1/admin/settings`;
	const credits: Setting = {
		name: "StartingCredits",
		kind: "integer",
		minimum: "3",
		maximum: "4000",
		value: "1234",
		storedValue: "1234",
		isValid: true,
	};
	const quota: Setting = { ...credits, name: "SubscriptionQuota.prodExample" };
	let backend: HttpTestingController;

	beforeEach(async () => {
		vi.useFakeTimers();
		TestBed.configureTestingModule({ providers: provideBackend() });
		backend = TestBed.inject(HttpTestingController);
		TestBed.createComponent(SettingSummary);
		await settle();
		backend.expectOne(tokenUrl).flush({ token: createAccessToken() });
		await settle();
	});

	afterEach(() => {
		vi.useRealTimers();
		backend.verify();
	});

	const show = (...settings: Setting[]) =>
		answer(backend.expectOne(settingsUrl), {
			appliesWithinSeconds: 90,
			settings,
		});

	it("says that all settings are valid", async () => {
		await show(credits, quota);

		expect(readTexts("p")).toEqual([
			"Alle gültig",
			"2 Einstellungen",
			"Keine fällt auf den Standard zurück",
		]);
	});

	it("names each setting that is invalid or missing", async () => {
		await show(
			{ ...credits, storedValue: "12a", isValid: false },
			{ ...credits, name: "RefineShoppingListItemPrice" },
			{ ...quota, storedValue: null, isValid: false },
		);

		expect(readTexts("p")).toEqual([
			"2 zu prüfen",
			"3 Einstellungen",
			"Dort gilt der Standard",
		]);
		expect(readTexts("li")).toEqual([
			"Startguthaben: ungültig",
			"Kontingent, Produkt prodExample: fehlt",
		]);
	});

	it("leads to the page of the first setting to check and from each to its own", async () => {
		await show(
			credits,
			{
				...credits,
				name: "SharedSubscriptionMaximumPersons",
				storedValue: "12a",
				isValid: false,
			},
			{ ...credits, name: "SomethingNew", storedValue: null, isValid: false },
		);

		expect(findLink("Einstellungen").getAttribute("href")).toBe("/abo-teilen");
		expect(findLink("Höchstzahl der Personen").getAttribute("href")).toBe(
			"/abo-teilen",
		);
		expect(findLink("SomethingNew").getAttribute("href")).toBe("/technik");
	});

	it("leads to the credits when all settings are valid", async () => {
		await show({ ...credits, name: "RenewalTolerance" }, credits);

		expect(findLink("Einstellungen").getAttribute("href")).toBe(
			"/credits-preise",
		);
	});

	it("keeps the focus on the retry until the settings are there, then moves it to their link", async () => {
		await refuse(backend.expectOne(settingsUrl), 503);
		const retry = findButton("Einstellungen erneut laden");
		retry.focus();
		await click("Einstellungen erneut laden");

		expect(readAlerts()).toEqual([]);
		expect(readTexts("[role=status]")).toEqual([
			"Die Einstellungen werden geladen.",
		]);
		expect(document.activeElement).toBe(retry);

		await show(credits);

		expect(document.activeElement).toBe(findLink("Einstellungen"));
	});
});
