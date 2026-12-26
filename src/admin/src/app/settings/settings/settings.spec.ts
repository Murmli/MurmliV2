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
	fill,
	findButton,
	findDialog,
	loseAnswer,
	readAlerts,
	readDialog,
	readHistory,
	readTexts,
	refuse,
	settle,
} from "../../../testing/page";
import type { Setting } from "../setting";
import { Settings } from "./settings";

describe("Settings", () => {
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
	const retention: Setting = {
		name: "RevenueCatEventRetention",
		kind: "duration",
		minimum: "1.00:00:00",
		maximum: "77.00:00:00",
		value: "11.00:00:00",
		storedValue: "11.00:00:00",
		isValid: true,
	};
	const shareable: Setting = {
		name: "SubscriptionShareable.prodExample",
		kind: "boolean",
		minimum: "false",
		maximum: "true",
		value: "true",
		storedValue: "true",
		isValid: true,
	};
	let backend: HttpTestingController;
	let page: HTMLElement;

	beforeEach(async () => {
		vi.useFakeTimers();
		TestBed.configureTestingModule({ providers: provideBackend() });
		backend = TestBed.inject(HttpTestingController);
		page = TestBed.createComponent(Settings).nativeElement;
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

	const expectChange = ({ name }: Setting) =>
		backend.expectOne({ method: "PUT", url: `${settingsUrl}/${name}` });

	const expectHistory = ({ name }: Setting) =>
		backend.expectOne(`${settingsUrl}/${name}/changes`);

	async function enter(...values: string[]): Promise<void> {
		page
			.querySelectorAll<HTMLInputElement>("form input")
			.forEach((input, index) => {
				fill(input, values[index]);
			});
		await settle();
	}

	const readEntry = () =>
		Array.from(
			page.querySelectorAll<HTMLInputElement>("form input"),
			(input) => input.value,
		);

	const readAlert = () => readAlerts()[0];

	const readValues = () =>
		Array.from(
			page.querySelectorAll("app-setting-item > dl dd:first-of-type"),
			(value) => value.textContent,
		);

	it("lists each setting with its explanation, readable value and range and says when a change applies", async () => {
		await show(credits);

		expect(page.querySelector("h2")?.textContent).toBe("Startguthaben");
		expect(page.textContent).toContain(
			"Credits, mit denen ein neues Konto beginnt.",
		);
		expect(page.textContent).toContain("StartingCredits");
		expect(readValues()).toEqual(["1.234"]);
		expect(page.textContent).toContain("3 bis 4.000");
		expect(page.textContent).toContain(
			"spätestens nach 1 Minute und 30 Sekunden überall",
		);
	});

	it("keeps the settings per product together by kind and names their product", async () => {
		await show(
			{ ...credits, name: "SubscriptionQuota.prodA" },
			{ ...shareable, name: "SubscriptionShareable.prodA" },
			{ ...credits, name: "SubscriptionQuota.prodB" },
		);

		expect(
			Array.from(page.querySelectorAll("section"), (section) =>
				Array.from(
					section.querySelectorAll("h2, h3"),
					(heading) => heading.textContent,
				),
			),
		).toEqual([
			["Kontingent", "Produkt prodA", "Produkt prodB"],
			["Abo teilbar", "Produkt prodA"],
		]);
	});

	it("shows a setting it does not know with its technical name", async () => {
		await show({ ...credits, name: "SomethingNew.prodA" });

		expect(page.querySelector("h2")?.textContent).toBe("SomethingNew.prodA");
		expect(readValues()).toEqual(["1.234"]);
	});

	it.each([
		["12a", "steht der ungültige Wert „12a“"],
		[null, "fehlt dieser Wert"],
	])(
		"says that the default applies when the database holds %s",
		async (storedValue, note) => {
			await show({ ...credits, storedValue, isValid: false }, retention);

			const [invalid, valid] = page.querySelectorAll("app-setting-item");
			expect(invalid.textContent).toContain(note);
			expect(invalid.textContent).toContain("deshalb gilt der Standard");
			expect(valid.textContent).not.toContain("Standard");
		},
	);

	it("offers a retry when the settings cannot be loaded", async () => {
		await refuse(backend.expectOne(settingsUrl), 503);

		expect(readAlert()).toBe("Die Einstellungen konnten nicht geladen werden.");

		await click("Erneut versuchen");
		await show(credits);

		expect(readValues()).toEqual(["1.234"]);
	});

	it.each([
		[credits, ["2"], "Dieser Wert ist nicht erlaubt. Erlaubt: 3 bis 4.000."],
		[credits, ["viel"], "Gib eine ganze Zahl ein. Erlaubt: 3 bis 4.000."],
		[
			retention,
			["77", "0", "0", "1"],
			"Dieser Wert ist nicht erlaubt. Erlaubt: 1 Tag bis 77 Tage.",
		],
		[
			retention,
			["", "", "", ""],
			"Gib die Dauer in ganzen Zahlen ein. Erlaubt: 1 Tag bis 77 Tage.",
		],
	])(
		"names the reason instead of asking for a confirmation: $name with %j",
		async (setting, entry, reason) => {
			await show(setting);
			page.querySelector<HTMLButtonElement>("app-setting-item button")?.click();
			await settle();
			await enter(...entry);
			await click("Speichern");

			expect(readAlert()).toBe(reason);
			expect(readDialog()).toBeNull();
		},
	);

	it("sends nothing before the confirmation and nothing after a cancellation with Escape", async () => {
		await show(credits);
		await click("Ändern: Startguthaben");
		await enter("2000");
		await click("Speichern");

		expect(readDialog()).toEqual([
			"Wert ändern?",
			"Startguthaben",
			"1.234",
			"2.000",
		]);

		findDialog()?.dispatchEvent(
			new KeyboardEvent("keydown", { bubbles: true, key: "Escape" }),
		);
		await settle();

		expect(readDialog()).toBeNull();
		expect(readEntry()).toEqual(["2000"]);
		expect(readValues()).toEqual(["1.234"]);
	});

	it("keeps the confirmation open after a click beside it", async () => {
		await show(credits);
		await click("Ändern: Startguthaben");
		await enter("2000");
		await click("Speichern");
		const backdrop = document.querySelector<HTMLElement>(
			".cdk-overlay-backdrop",
		);
		backdrop?.click();
		await settle();

		expect(backdrop).not.toBeNull();
		expect(readDialog()).toEqual([
			"Wert ändern?",
			"Startguthaben",
			"1.234",
			"2.000",
		]);
	});

	it("keeps the confirmation open when the second click of a double click lands on its button", async () => {
		await show(credits);
		await click("Ändern: Startguthaben");
		await enter("2000");
		await click("Speichern");
		findButton("Ändern").dispatchEvent(
			new MouseEvent("click", { bubbles: true, detail: 2 }),
		);
		await settle();

		expect(readDialog()).toEqual([
			"Wert ändern?",
			"Startguthaben",
			"1.234",
			"2.000",
		]);
	});

	it("blocks the page behind only while the confirmation is open", async () => {
		const root = document.createElement("app-root");
		document.body.append(root);
		onTestFinished(() => root.remove());
		await show(credits);
		await click("Ändern: Startguthaben");
		await enter("2000");
		await click("Speichern");

		expect(root.hasAttribute("inert")).toBe(true);

		await click("Abbrechen");

		expect(root.hasAttribute("inert")).toBe(false);
	});

	it("sends the new value once with the stored text the person saw and shows the answer", async () => {
		await show({ ...credits, storedValue: "+1234" }, retention);
		await click("Ändern: Startguthaben");
		await enter("2.000");
		await click("Speichern");
		await click("Ändern");
		const change = expectChange(credits);

		expect(change.request.body).toEqual({
			value: "2000",
			expectedValue: "+1234",
		});

		await click("Speichern");
		await answer(change, { ...credits, value: "2000", storedValue: "2000" });

		expect(readValues()).toEqual(["2.000", "11 Tage"]);
		expect(
			page.querySelector("app-setting-item [role=status]")?.textContent,
		).toBe(
			"Gespeichert. Der neue Wert gilt spätestens nach 1 Minute und 30 Sekunden überall.",
		);
		expect(page.querySelector("form")).toBeNull();
		expect(document.activeElement).toBe(findButton("Ändern: Startguthaben"));
	});

	it.each([
		["12a", "1.234 (Standard, in der Datenbank steht „12a“)"],
		[null, "1.234 (Standard, kein Eintrag)"],
	])(
		"stores the default over the invalid entry %s when the person confirms it and says what it replaces",
		async (storedValue, oldValue) => {
			await show({ ...credits, storedValue, isValid: false });
			await click("Ändern: Startguthaben");
			await click("Speichern");

			expect(readDialog()).toEqual([
				"Wert ändern?",
				"Startguthaben",
				oldValue,
				"1.234",
			]);

			await click("Ändern");

			expect(expectChange(credits).request.body).toEqual({
				value: "1234",
				expectedValue: storedValue,
			});
		},
	);

	it("says that a value already applies only after comparing it with the database", async () => {
		await show(credits);
		await click("Ändern: Startguthaben");
		await click("Speichern");

		expect(readAlert()).toBeUndefined();

		await show(credits);

		expect(readAlert()).toBe("Dieser Wert gilt schon.");
		expect(readDialog()).toBeNull();
	});

	it("keeps the editor open when the person cancels while it compares the entry with the database or saves it", async () => {
		await show(credits);
		await click("Ändern: Startguthaben");
		await click("Speichern");
		await click("Abbrechen");

		expect(readEntry()).toEqual(["1234"]);

		await show(credits);
		await enter("2000");
		await click("Speichern");
		await click("Ändern");
		await click("Abbrechen");

		expect(readEntry()).toEqual(["2000"]);
		expectChange(credits);
	});

	it("shows the current value instead of confirming one that no longer applies", async () => {
		await show(credits);
		await click("Verlauf: Startguthaben");
		await answer(expectHistory(credits), { changes: [] });
		await click("Ändern: Startguthaben");
		await click("Speichern");
		await show({ ...credits, value: "3000", storedValue: "3000" });
		await answer(expectHistory(credits), { changes: [] });

		expect(readAlert()).toContain(
			"Der Wert wurde inzwischen geändert, jetzt gilt 3.000.",
		);
		expect(readValues()).toEqual(["3.000"]);
		expect(readEntry()).toEqual(["1234"]);
		expect(readDialog()).toBeNull();
	});

	it("does not claim that a value already applies when the current one cannot be loaded", async () => {
		await show(credits);
		await click("Ändern: Startguthaben");
		await click("Speichern");
		await refuse(backend.expectOne(settingsUrl), 503);

		expect(readAlert()).toContain(
			"Der aktuelle Wert konnte nicht geladen werden.",
		);
		expect(readEntry()).toEqual(["1234"]);
	});

	it("changes a setting with Ja and Nein", async () => {
		await show(shareable);
		await click("Ändern: Abo teilbar, Produkt prodExample");
		page.querySelector<HTMLInputElement>("form input[value=false]")?.click();
		await settle();
		await click("Speichern");

		expect(readDialog()).toEqual([
			"Wert ändern?",
			"Abo teilbar, Produkt prodExample",
			"Ja",
			"Nein",
		]);

		await click("Ändern");

		expect(expectChange(shareable).request.body).toEqual({
			value: "false",
			expectedValue: "true",
		});
	});

	it.each([
		["10", true],
		["12", false],
	])(
		"warns before a retention of %s days instead of 11 deletes data: %s",
		async (days, isWarning) => {
			await show(retention);
			await click("Ändern: Aufbewahrung der RevenueCat-Ereignisse");
			await enter(days, "0", "0", "0");
			await click("Speichern");

			expect(
				readDialog()?.some((text) => text?.includes("endgültig gelöscht")),
			).toBe(isWarning);
		},
	);

	it("shows the value of the other person after a conflict, keeps the entry and lets the person decide again", async () => {
		await show(credits, retention);
		await click("Verlauf: Startguthaben");
		await answer(expectHistory(credits), { changes: [] });
		await click("Ändern: Startguthaben");
		await enter("2000");
		await click("Speichern");
		await click("Ändern");
		await refuse(expectChange(credits), 409, "setting-changed");
		await show(
			{ ...credits, value: "3000", storedValue: "3000" },
			{ ...retention, value: "12.00:00:00", storedValue: "12.00:00:00" },
		);
		await answer(expectHistory(credits), {
			changes: [
				{
					oldValue: "1234",
					newValue: "3000",
					changedAt: 0,
					changedBy: "Erika Beispiel",
				},
			],
		});

		expect(readAlert()).toContain(
			"Der Wert wurde inzwischen geändert, jetzt gilt 3.000.",
		);
		expect(readValues()).toEqual(["3.000", "11 Tage"]);
		expect(page.textContent).toContain("Erika Beispiel");
		expect(readEntry()).toEqual(["2000"]);
		expect(readDialog()).toBeNull();

		await click("Speichern");
		await click("Ändern");

		expect(expectChange(credits).request.body).toEqual({
			value: "2000",
			expectedValue: "3000",
		});
	});

	it("keeps the page and the entry when the current value cannot be loaded after a conflict", async () => {
		await show(credits);
		await click("Ändern: Startguthaben");
		await enter("2000");
		await click("Speichern");
		await click("Ändern");
		await refuse(expectChange(credits), 409, "setting-changed");
		await refuse(backend.expectOne(settingsUrl), 503);

		expect(readAlert()).toContain("konnte aber nicht geladen werden");
		expect(readEntry()).toEqual(["2000"]);
	});

	it("names the range when the server rejects the value", async () => {
		await show(credits);
		await click("Ändern: Startguthaben");
		await enter("2000");
		await click("Speichern");
		await click("Ändern");
		await refuse(expectChange(credits), 400, "setting-value-invalid");

		expect(readAlert()).toBe(
			"Der Server hat diesen Wert abgelehnt. Erlaubt: 3 bis 4.000.",
		);
		expect(readEntry()).toEqual(["2000"]);
	});

	it("keeps the entry after a failure and sends it again on request", async () => {
		await show(credits);
		await click("Ändern: Startguthaben");
		await enter("2000");
		await click("Speichern");
		await click("Ändern");
		await loseAnswer(expectChange(credits));
		await show(credits);

		expect(readAlert()).toContain("Das Speichern ist fehlgeschlagen.");
		expect(readEntry()).toEqual(["2000"]);
		expect(readValues()).toEqual(["1.234"]);

		await click("Speichern");
		await click("Ändern");
		await answer(expectChange(credits), {
			...credits,
			value: "2000",
			storedValue: "2000",
		});

		expect(readValues()).toEqual(["2.000"]);
	});

	it("reports the change as saved when only its answer got lost", async () => {
		await show(credits);
		await click("Ändern: Startguthaben");
		await enter("2000");
		await click("Speichern");
		await click("Ändern");
		await loseAnswer(expectChange(credits));
		await show({ ...credits, value: "2000", storedValue: "2000" });

		expect(
			page.querySelector("app-setting-item [role=status]")?.textContent,
		).toContain("Gespeichert.");
		expect(readAlert()).toBeUndefined();
		expect(readValues()).toEqual(["2.000"]);
		expect(page.querySelector("form")).toBeNull();
	});

	it("says that the outcome is unclear when the current value cannot be loaded after a failure", async () => {
		await show(credits);
		await click("Ändern: Startguthaben");
		await enter("2000");
		await click("Speichern");
		await click("Ändern");
		await loseAnswer(expectChange(credits));
		await loseAnswer(backend.expectOne(settingsUrl));

		expect(readAlert()).toContain(
			"Es ist unklar, ob der Wert gespeichert wurde.",
		);
		expect(readEntry()).toEqual(["2000"]);
	});

	it("loads the history only on demand and names a deleted account", async () => {
		await show(retention);
		backend.expectNone(`${settingsUrl}/${retention.name}/changes`);
		await click("Verlauf: Aufbewahrung der RevenueCat-Ereignisse");
		await answer(expectHistory(retention), {
			changes: [
				{
					oldValue: "bald",
					newValue: "11.00:00:00",
					changedAt: new Date(2026, 11, 24, 8, 5).getTime(),
					changedBy: "Erika Beispiel",
				},
				{
					oldValue: null,
					newValue: "1.02:00:00",
					changedAt: new Date(2026, 0, 2, 18, 30).getTime(),
					changedBy: null,
				},
			],
		});

		expect(readHistory()).toEqual([
			["24.12.2026, 08:05 Uhr, Erika Beispiel", "„bald“", "11 Tage"],
			[
				"02.01.2026, 18:30 Uhr, Gelöschtes Konto",
				"kein Eintrag",
				"1 Tag und 2 Stunden",
			],
		]);
	});

	it("shows the own change in a history that was still loading when it was saved", async () => {
		await show(credits);
		await click("Verlauf: Startguthaben");
		const outdatedHistory = expectHistory(credits);
		await click("Ändern: Startguthaben");
		await enter("2000");
		await click("Speichern");
		await click("Ändern");
		await answer(expectChange(credits), {
			...credits,
			value: "2000",
			storedValue: "2000",
		});
		await answer(expectHistory(credits), {
			changes: [
				{
					oldValue: "1234",
					newValue: "2000",
					changedAt: 0,
					changedBy: "Erika Beispiel",
				},
			],
		});

		expect(outdatedHistory.cancelled).toBe(true);
		expect(page.querySelector("li")?.textContent).toContain("Erika Beispiel");
	});

	it("offers a retry when the history cannot be loaded", async () => {
		await show(credits);
		await click("Verlauf: Startguthaben");
		await refuse(expectHistory(credits), 503);

		expect(readAlert()).toBe("Der Verlauf konnte nicht geladen werden.");

		await click("Verlauf erneut laden");
		await answer(expectHistory(credits), { changes: [] });

		expect(page.querySelector("li")?.textContent).toBe(
			"Bisher keine Änderung.",
		);
	});

	describe("copying all values for the secret", () => {
		const writeText = vi.fn();

		beforeEach(() => {
			writeText.mockResolvedValue(undefined);
			vi.stubGlobal("navigator", { clipboard: { writeText } });
		});

		afterEach(() => {
			vi.resetAllMocks();
			vi.unstubAllGlobals();
		});

		it("copies the values in force as one JSON object of texts", async () => {
			await show(
				{ ...credits, storedValue: "12a", isValid: false },
				retention,
				shareable,
			);
			await click("BILLING_DEFAULTS kopieren");

			expect(writeText).toHaveBeenCalledExactlyOnceWith(
				'{"StartingCredits":"1234","RevenueCatEventRetention":"11.00:00:00","SubscriptionShareable.prodExample":"true"}',
			);
		});

		it("withdraws its confirmation once a value has changed and then copies the new value", async () => {
			await show(credits);
			await click("BILLING_DEFAULTS kopieren");

			expect(readTexts("app-copy-text [role=status]")).toEqual([
				"BILLING_DEFAULTS kopiert.",
			]);

			await click("Ändern: Startguthaben");
			await enter("2000");
			await click("Speichern");
			await click("Ändern");
			await answer(expectChange(credits), {
				...credits,
				value: "2000",
				storedValue: "2000",
			});

			expect(readTexts("app-copy-text [role=status]")).toEqual([""]);

			await click("BILLING_DEFAULTS kopieren");

			expect(writeText).toHaveBeenLastCalledWith('{"StartingCredits":"2000"}');
		});
	});
});
