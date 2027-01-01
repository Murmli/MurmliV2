import {
	HttpTestingController,
	type TestRequest,
} from "@angular/common/http/testing";
import { type ComponentFixture, TestBed } from "@angular/core/testing";
import {
	apiOrigin,
	createAccessToken,
	provideBackend,
	tokenUrl,
} from "../../../testing/backend";
import {
	accepts,
	answer,
	click,
	fill,
	findButton,
	findDialog,
	findInputs,
	findLink,
	loseAnswer,
	readAlerts,
	readDialog,
	readHistory,
	readTexts,
	refuse,
	settle,
} from "../../../testing/page";
import { findSettingText } from "../../shared/setting-text";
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
	const quota: Setting = {
		...credits,
		name: "SubscriptionQuota.prodExample",
		value: "77",
		storedValue: "77",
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
	let fixture: ComponentFixture<Settings>;
	let page: HTMLElement;

	beforeEach(async () => {
		vi.useFakeTimers();
		TestBed.configureTestingModule({ providers: provideBackend() });
		backend = TestBed.inject(HttpTestingController);
		fixture = TestBed.createComponent(Settings);
		fixture.componentRef.setInput("page", "/credits-preise");
		page = fixture.nativeElement;
		await settle();
		backend.expectOne(tokenUrl).flush({ token: createAccessToken() });
		await settle();
	});

	afterEach(() => {
		vi.restoreAllMocks();
		vi.useRealTimers();
		backend.verify();
	});

	/** On the page of the first setting. */
	function show(...settings: Setting[]): Promise<void> {
		fixture.componentRef.setInput(
			"page",
			findSettingText(settings[0].name).page,
		);
		return answer(backend.expectOne(settingsUrl), {
			appliesWithinSeconds: 90,
			settings,
		});
	}

	const expectChange = ({ name }: Setting) =>
		backend.expectOne({ method: "PUT", url: `${settingsUrl}/${name}` });

	const expectHistory = ({ name }: Setting) =>
		backend.expectOne(`${settingsUrl}/${name}/changes`);

	async function enter(...values: string[]): Promise<void> {
		findInputs().forEach((input, index) => {
			fill(input, values[index]);
		});
		await settle();
	}

	const readEntry = () => findInputs().map((input) => input.value);

	const readAlert = () => readAlerts()[0];

	const readValues = () => readTexts("[scope=row] + td > span:first-child");

	/** The heading of each section, followed by the row headers below it. */
	const readSections = () =>
		Array.from(page.querySelectorAll("section"), (section) =>
			readTexts("h2, [scope=row]", section),
		);

	it("lists each setting with its explanation, readable value and range and says when a change applies", async () => {
		await show(
			{ ...credits, name: "SharedSubscriptionMaximumPersons" },
			{ ...retention, name: "SharedSubscriptionJoinLifetime" },
		);

		expect(
			readTexts("p").filter(
				(text) => text === "Wie viele Personen eine Abo-Teilung höchstens hat.",
			),
		).toHaveLength(1);
		expect(page.textContent).toContain("SharedSubscriptionMaximumPersons");
		expect(readValues()).toEqual(["1.234", "11 Tage"]);
		expect(readTexts("[scope=row] + td > p")).toEqual([
			"Erlaubt: 3 bis 4.000",
			"Erlaubt: 1 Tag bis 77 Tage",
		]);
		expect(page.textContent).toContain(
			"spätestens nach 1 Minute und 30 Sekunden überall",
		);
	});

	it("puts the settings of a section together, also when others stand between them", async () => {
		await show(
			retention,
			{ ...retention, name: "RenewalTolerance" },
			{ ...retention, name: "RevenueCatDeletionRetention" },
		);

		expect(readSections()).toEqual([
			[
				"RevenueCat",
				"Aufbewahrung der RevenueCat-Ereignisse",
				"Aufbewahrung der Löschvermerke für RevenueCat",
			],
			["Toleranzen", "Toleranz nach dem Abo-Ende"],
		]);
	});

	it("keeps the settings per product together by kind and names their product", async () => {
		await show({ ...quota, name: "SubscriptionQuota.prodA" }, credits, {
			...quota,
			name: "SubscriptionQuota.prodB",
		});

		expect(readSections()).toEqual([
			["Kontingent", "prodA", "prodB"],
			["Credits", "Startguthaben"],
		]);
		expect(
			readTexts("p").filter((text) =>
				text?.startsWith("Credits für einen bezahlten Zeitraum"),
			),
		).toHaveLength(1);
	});

	it("shows settings it does not know with their technical name in a section of their own", async () => {
		await show(
			retention,
			{ ...credits, name: "SomethingNew.prodA" },
			{ ...credits, name: "SomethingElse" },
		);

		expect(readSections()).toEqual([
			["RevenueCat", "Aufbewahrung der RevenueCat-Ereignisse"],
			["Weitere", "SomethingNew.prodA", "SomethingElse"],
		]);
		expect(readValues()).toEqual(["11 Tage", "1.234", "1.234"]);
	});

	it.each([
		["12a", "steht der ungültige Wert „12a“"],
		[null, "fehlt dieser Wert"],
	])(
		"says that the default applies when the database holds %s",
		async (storedValue, note) => {
			await show({ ...credits, storedValue, isValid: false }, quota);

			const [invalid, valid] = page.querySelectorAll("tbody");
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
			"Gib die Dauer in ganzen Zahlen ein, Sekunden auch mit Komma. Erlaubt: 1 Tag bis 77 Tage.",
		],
	])(
		"names the reason instead of asking for a confirmation: $name with %j",
		async (setting, entry, reason) => {
			await show(setting);
			page.querySelector<HTMLButtonElement>("tbody button")?.click();
			await settle();
			await enter(...entry);
			await click("Speichern");

			expect(readAlert()).toBe(reason);
			expect(readDialog()).toBeNull();
		},
	);

	it.each([
		[credits, [false]],
		[retention, [false, false, false, true]],
	])(
		"takes a typed comma only in the seconds of a duration: $name",
		async (setting, accepted) => {
			await show(setting);
			page.querySelector<HTMLButtonElement>("tbody button")?.click();
			await settle();

			expect(findInputs().map((input) => accepts(input, ","))).toEqual(
				accepted,
			);
		},
	);

	it("explains an entry as soon as it is invalid and withdraws the message once it is valid", async () => {
		await show(credits);
		await click("Ändern: Startguthaben");

		expect(readAlerts()).toEqual([]);

		await enter("1.5");

		expect(readAlerts()).toEqual([
			"Gib eine ganze Zahl ein. Erlaubt: 3 bis 4.000.",
		]);

		await enter("15");

		expect(readAlerts()).toEqual([]);
	});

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
		await show({ ...credits, storedValue: "+1234" }, quota);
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

		expect(readValues()).toEqual(["2.000", "77"]);
		expect(page.querySelector("tbody [role=status]")?.textContent).toBe(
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
		["a shorter retention", retention, ["10", "0", "0", "0"], true],
		["a longer retention", retention, ["12", "0", "0", "0"], false],
		["fewer credits", credits, ["1000"], false],
	])(
		"warns with a red button only before a change that deletes data: %s",
		async (_, setting, entry, isWarning) => {
			await show(setting);
			page.querySelector<HTMLButtonElement>("tbody button")?.click();
			await settle();
			await enter(...entry);
			await click("Speichern");

			expect(
				readDialog()?.some((text) => text?.includes("endgültig gelöscht")),
			).toBe(isWarning);
			expect(findButton("Ändern").classList.contains("bg-destructive")).toBe(
				isWarning,
			);
		},
	);

	it("shows the value of the other person after a conflict, keeps the entry and lets the person decide again", async () => {
		await show(credits, quota);
		await click("Verlauf: Startguthaben");
		await answer(expectHistory(credits), { changes: [] });
		await click("Ändern: Startguthaben");
		await enter("2000");
		await click("Speichern");
		await click("Ändern");
		await refuse(expectChange(credits), 409, "setting-changed");
		await show(
			{ ...credits, value: "3000", storedValue: "3000" },
			{ ...quota, value: "78", storedValue: "78" },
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
		expect(readValues()).toEqual(["3.000", "77"]);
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

		expect(page.querySelector("tbody [role=status]")?.textContent).toContain(
			"Gespeichert.",
		);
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

	it.each([
		[
			"saved",
			(change: TestRequest) =>
				answer(change, { ...credits, value: "2000", storedValue: "2000" }),
		],
		[
			"found to be changed",
			async (change: TestRequest) => {
				await refuse(change, 409, "setting-changed");
				await show({ ...credits, value: "3000", storedValue: "3000" });
			},
		],
	])(
		"leaves no message in the console when the person leaves the page before the value is %s",
		async (_, finish) => {
			const warn = vi.spyOn(console, "warn");
			const error = vi.spyOn(console, "error");
			await show(credits);
			await click("Ändern: Startguthaben");
			await enter("2000");
			await click("Speichern");
			await click("Ändern");
			const change = expectChange(credits);
			fixture.destroy();
			await finish(change);

			expect(warn).not.toHaveBeenCalled();
			expect(error).not.toHaveBeenCalled();
		},
	);

	it("loads the history only on demand, names a deleted account and closes the history again", async () => {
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

		await click("Verlauf: Aufbewahrung der RevenueCat-Ereignisse");

		expect(page.querySelector("app-change-history")).toBeNull();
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

	it("offers a retry when the history cannot be loaded, says that it loads again and moves the focus to the changes", async () => {
		await show(credits);
		await click("Verlauf: Startguthaben");
		await refuse(expectHistory(credits), 503);

		expect(readAlert()).toBe("Der Verlauf konnte nicht geladen werden.");

		const button = findButton("Verlauf erneut laden");
		button.focus();
		await click("Verlauf erneut laden");
		await click("Verlauf erneut laden");

		expect(readTexts("app-change-history [role=status]")).toEqual([
			"Der Verlauf wird geladen.",
		]);
		expect(readAlert()).toBeUndefined();
		expect(document.activeElement).toBe(button);

		await answer(expectHistory(credits), { changes: [] });

		expect(page.querySelector("li")?.textContent).toBe(
			"Bisher keine Änderung.",
		);
		expect(document.activeElement).toBe(page.querySelector("ol"));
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

		it("copies the values in force of all pages as one JSON object of texts", async () => {
			await show(
				retention,
				{ ...credits, storedValue: "12a", isValid: false },
				shareable,
			);
			await click("BILLING_DEFAULTS kopieren");

			expect(writeText).toHaveBeenCalledExactlyOnceWith(
				'{"RevenueCatEventRetention":"11.00:00:00","StartingCredits":"1234","SubscriptionShareable.prodExample":"true"}',
			);
		});

		it.each([credits, shareable])(
			"leads to the values from the page of $name",
			async (setting) => {
				await show(setting);

				expect(page.querySelector("app-copy-text")).toBeNull();
				expect(findLink("Technik").getAttribute("href")).toBe("/technik");
			},
		);

		it("withdraws its confirmation once a value has changed and then copies the new value", async () => {
			await show(retention);
			await click("BILLING_DEFAULTS kopieren");

			expect(readTexts("app-copy-text [role=status]")).toEqual([
				"BILLING_DEFAULTS kopiert.",
			]);

			await click("Ändern: Aufbewahrung der RevenueCat-Ereignisse");
			await enter("12", "0", "0", "0");
			await click("Speichern");
			await click("Ändern");
			await answer(expectChange(retention), {
				...retention,
				value: "12.00:00:00",
				storedValue: "12.00:00:00",
			});

			expect(readTexts("app-copy-text [role=status]")).toEqual([""]);

			await click("BILLING_DEFAULTS kopieren");

			expect(writeText).toHaveBeenLastCalledWith(
				'{"RevenueCatEventRetention":"12.00:00:00"}',
			);
		});
	});
});
