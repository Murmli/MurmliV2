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
	answer,
	click,
	fill,
	findButton,
	loseAnswer,
	readAlerts,
	readDialog,
	readHistory,
	readText,
	readTexts,
	refuse,
	settle,
} from "../../../testing/page";
import type { AiKey, AiKeyChange, AiKeyList } from "../ai-key";
import { AiKeys } from "./ai-keys";

describe("AiKeys", () => {
	const keysUrl = `${apiOrigin}/v1/admin/ai/keys`;
	const secret = "invented-value-for-tests-wxyz";
	const first = createKey("id-1", "Erster", "ab12");
	const second = createKey("id-2", "Zweiter", "cd34");
	const third = createKey("id-3", "Dritter", "ef56");
	const added = createKey("id-new", "Neuer", "wxyz");
	const saved =
		"Gespeichert. Die Änderung gilt spätestens nach 2 Minuten überall.";
	const failed = "Das Speichern ist fehlgeschlagen. Bitte versuche es erneut.";
	const conflicted =
		"Die Schlüssel wurden inzwischen geändert, hier steht jetzt der aktuelle Stand. Es wurde nichts gespeichert, entscheide neu.";
	const unclear =
		"Es ist unklar, ob die Änderung gespeichert wurde. Lade die Schlüssel neu, bevor du es noch einmal versuchst.";
	const outdated =
		"Die Schlüssel konnten nicht neu geladen werden. Diese Seite zeigt vielleicht einen alten Stand.";
	const keyRefused =
		"Ein Schlüssel hat 20 bis 500 Zeichen, ohne Leerzeichen, Komma und Anführungszeichen.";
	const scrollIntoView = vi.fn<(this: Element) => void>();
	let backend: HttpTestingController;
	let fixture: ComponentFixture<AiKeys>;
	let page: HTMLElement;

	beforeEach(async () => {
		vi.useFakeTimers();
		// Missing in jsdom
		Element.prototype.scrollIntoView = scrollIntoView.mockClear();
		TestBed.configureTestingModule({ providers: provideBackend() });
		backend = TestBed.inject(HttpTestingController);
		fixture = TestBed.createComponent(AiKeys);
		page = fixture.nativeElement;
		await settle();
		backend.expectOne(tokenUrl).flush({ token: createAccessToken() });
		await settle();
	});

	afterEach(() => {
		vi.useRealTimers();
		vi.restoreAllMocks();
		backend.verify();
	});

	function createKey(id: string, name: string, lastCharacters: string): AiKey {
		return {
			id,
			provider: "anthropic",
			name,
			lastCharacters,
			isReadable: true,
		};
	}

	const createChange = (
		{ provider, name, lastCharacters }: AiKey,
		oldPosition: number | null,
		newPosition: number | null,
	): AiKeyChange => ({
		provider,
		name,
		lastCharacters,
		oldPosition,
		newPosition,
		changedAt: new Date(2026, 1, 3, 4, 5).getTime(),
		changedBy: "Erika Beispiel",
	});

	const expectList = () => backend.expectOne({ method: "GET", url: keysUrl });

	const show = (keys: AiKey[], changes: AiKeyChange[] = []) =>
		answer(expectList(), {
			appliesWithinSeconds: 120,
			keys,
			changes,
		} satisfies AiKeyList);

	const expectAddition = () =>
		backend.expectOne({ method: "POST", url: keysUrl });

	const expectMove = ({ id }: AiKey) =>
		backend.expectOne({ method: "PUT", url: `${keysUrl}/${id}/position` });

	const expectRemoval = ({ id }: AiKey) =>
		backend.expectOne({ method: "DELETE", url: `${keysUrl}/${id}` });

	const findInputs = () =>
		Array.from(page.querySelectorAll<HTMLInputElement>("form input"));

	async function enter(...values: string[]): Promise<void> {
		findInputs().forEach((input, index) => {
			fill(input, values[index]);
		});
		await settle();
	}

	const readEntry = () => findInputs().map((input) => input.value);

	const readKeys = () =>
		Array.from(page.querySelectorAll("table"), (table) => [
			readText(table.querySelectorAll("h2")[0]),
			...Array.from(table.querySelectorAll("tr:has([scope=row])"), (key) =>
				readTexts("td:not(:last-child), th", key).join(" "),
			),
		]);

	const readOrders = () =>
		Array.from(document.querySelectorAll("#confirm-dialog ol"), (order) =>
			readTexts("li", order),
		);

	async function submit(name = "Neuer", key = secret): Promise<void> {
		await click("Schlüssel anlegen");
		await enter(name, key);
		await click("Speichern");
	}

	/** Up to the request, whose answer is still open. */
	async function add(): Promise<TestRequest> {
		await submit();
		await click("Anlegen");
		return expectAddition();
	}

	async function moveUp(key: AiKey): Promise<TestRequest> {
		await click(`Nach oben: ${key.name}`);
		await click("Verschieben");
		return expectMove(key);
	}

	async function remove(key: AiKey): Promise<TestRequest> {
		await click(`Entfernen: ${key.name}`);
		await click("Entfernen");
		return expectRemoval(key);
	}

	it("shows the keys of each provider in the order of their use and marks the unreadable ones", async () => {
		await show([
			first,
			{ ...second, isReadable: false },
			{ ...third, provider: "other-provider" },
		]);

		expect(readKeys()).toEqual([
			[
				"Anthropic",
				"Position 1 Erster …ab12",
				"Position 2 Zweiter …cd34 Nicht lesbar",
			],
			["other-provider", "Position 1 Dritter …ef56"],
		]);
		expect(readTexts(".warning-box")).toEqual([
			"Mindestens ein Schlüssel ist mit dem jetzigen Zertifikat nicht lesbar, Murmli überspringt ihn. Lege ihn neu an und entferne den alten Eintrag.",
		]);
		expect(page.textContent).toContain(
			"Eine Änderung gilt spätestens nach 2 Minuten überall.",
		);
	});

	it("says what a missing key means", async () => {
		await show([]);

		expect(readKeys()).toEqual([["Anthropic"]]);
		expect(page.querySelector("tbody")?.textContent).toContain(
			"Kein Schlüssel eingetragen. Ohne Schlüssel kann Murmli die KI nicht nutzen.",
		);
		expect(readTexts(".warning-box")).toEqual([]);
	});

	it("offers a retry when the keys cannot be loaded", async () => {
		await refuse(expectList(), 503);

		expect(readAlerts()).toEqual([
			"Die Schlüssel konnten nicht geladen werden.",
		]);

		await click("Erneut versuchen");
		await show([first]);

		expect(readKeys()).toEqual([["Anthropic", "Position 1 Erster …ab12"]]);
	});

	it("says in the history what happened to which key", async () => {
		await show(
			[first],
			[
				{ ...createChange(second, 2, null), changedBy: null },
				createChange(second, 1, 2),
				createChange(second, null, 1),
			],
		);
		await click("Verlauf: Anthropic");

		expect(readHistory()).toEqual([
			[
				"03.02.2026, 04:05 Uhr, Gelöschtes Konto",
				"Entfernt: Zweiter (…cd34)",
				"Position 2",
				"kein Eintrag",
			],
			[
				"03.02.2026, 04:05 Uhr, Erika Beispiel",
				"Verschoben: Zweiter (…cd34)",
				"Position 1",
				"Position 2",
			],
			[
				"03.02.2026, 04:05 Uhr, Erika Beispiel",
				"Angelegt: Zweiter (…cd34)",
				"kein Eintrag",
				"Position 1",
			],
		]);

		await click("Verlauf: Anthropic");

		expect(readHistory()).toEqual([]);
	});

	it("adds a key at the end after the confirmation and forgets it once it is saved", async () => {
		await show([first, second]);
		await submit(" Neuer ");

		expect(readDialog()).toEqual([
			"Schlüssel anlegen?",
			"Anthropic",
			"Neuer",
			"…wxyz",
			"3",
		]);

		await click("Anlegen");
		const addition = expectAddition();

		expect(addition.request.body).toEqual({
			provider: "anthropic",
			name: "Neuer",
			key: secret,
			expectedKeyIds: ["id-1", "id-2"],
		});
		expect(readTexts("[role=status]")).toEqual([
			"Der Schlüssel wird getestet und gespeichert.",
		]);

		await answer(addition, added);
		await show([first, second, added]);

		expect(readTexts("[role=status]")).toEqual([saved]);
		expect(readKeys()).toEqual([
			[
				"Anthropic",
				"Position 1 Erster …ab12",
				"Position 2 Zweiter …cd34",
				"Position 3 Neuer …wxyz",
			],
		]);
		expect(page.querySelector("form")).toBeNull();
		expect(document.activeElement).toBe(findButton("Schlüssel anlegen"));

		await click("Schlüssel anlegen");

		expect(readEntry()).toEqual(["", ""]);
		expect(readTexts("[role=status]")).toEqual([]);
	});

	it("forgets a key that was not saved once the person cancels", async () => {
		await show([]);
		await submit();
		await click("Abbrechen");

		expect(readDialog()).toBeNull();
		expect(readEntry()).toEqual(["Neuer", secret]);

		await click("Abbrechen");
		await click("Schlüssel anlegen");

		expect(readEntry()).toEqual(["", ""]);
	});

	it("shows the whole key nowhere and puts it in no address", async () => {
		const expectHidden = () =>
			expect(document.documentElement.outerHTML).not.toContain(secret);
		await show([]);
		await submit(`Mein ${secret}`);

		expectHidden();

		await enter("Neuer", secret);
		await click("Speichern");

		expect(readDialog()).toContain("…wxyz");
		expectHidden();

		await click("Anlegen");
		const addition = expectAddition();

		expect(addition.request.urlWithParams).toBe(keysUrl);
		expectHidden();

		await refuse(addition, 400, "ai-key-not-accepted", { reason: "invalid" });

		expectHidden();
	});

	it("masks the key without making it a password the browser offers to save", async () => {
		await show([]);
		await click("Schlüssel anlegen");
		const input = findInputs()[1];

		expect(input.type).toBe("text");
		expect(input.autocomplete).toBe("off");
		expect(input.classList).toContain("[-webkit-text-security:disc]");
	});

	it.each([
		["", "Gib einen Namen mit höchstens 100 Zeichen ein."],
		[" ", "Gib einen Namen mit höchstens 100 Zeichen ein."],
		["n".repeat(101), "Gib einen Namen mit höchstens 100 Zeichen ein."],
		[`Alt ${secret}`, "Der Name darf keinen Schlüssel enthalten."],
		[secret.toUpperCase(), "Der Name darf keinen Schlüssel enthalten."],
		["Alt SK-ANT-beispiel", "Der Name darf keinen Schlüssel enthalten."],
	])("refuses the name %j", async (name, message) => {
		await show([]);
		await submit(name);

		expect(readAlerts()).toEqual([message]);
		expect(readDialog()).toBeNull();
		expect(document.activeElement).toBe(findInputs()[0]);
	});

	it.each([
		"",
		"k".repeat(19),
		"k".repeat(501),
		`${secret} `,
		`${secret},`,
		`${secret}"`,
		`${secret}ä`,
	])("refuses the key %j", async (key) => {
		await show([]);
		await submit("Neuer", key);

		expect(readAlerts()).toEqual([keyRefused]);
		expect(readDialog()).toBeNull();
		expect(document.activeElement).toBe(findInputs()[1]);
	});

	it.each(["k".repeat(20), "~".repeat(500), "!#$%&'()*+-./:;<=>?@"])(
		"takes a name with 100 characters and the key %j",
		async (key) => {
			await show([]);
			await submit("n".repeat(100), key);

			expect(readAlerts()).toEqual([]);
			expect(readDialog()?.[0]).toBe("Schlüssel anlegen?");

			await click("Abbrechen");
		},
	);

	it("explains an entry as soon as it is invalid, but not while it is empty from the start", async () => {
		await show([]);
		await click("Schlüssel anlegen");

		expect(readAlerts()).toEqual([]);

		// The first characters of a key typed by hand can be part of any name
		await enter("Neuer", "N");

		expect(readAlerts()).toEqual([keyRefused]);
	});

	it.each([
		[
			400,
			"ai-key-not-accepted",
			"invalid",
			"Der Anbieter kennt diesen Schlüssel nicht, oder er ist gesperrt oder abgelaufen.",
		],
		[
			400,
			"ai-key-not-accepted",
			"forbidden",
			"Der Schlüssel hat beim Anbieter nicht die nötigen Rechte.",
		],
		[
			400,
			"ai-key-not-accepted",
			"exhausted",
			"Das Guthaben oder Limit zu diesem Schlüssel ist erschöpft.",
		],
		[
			400,
			"ai-key-not-accepted",
			"other",
			"Der Anbieter hat den Testaufruf abgelehnt. Prüfe, ob der Schlüssel zu genau einem Workspace gehört.",
		],
		[
			400,
			"ai-key-not-accepted",
			"reason-of-a-newer-version",
			"Der Anbieter hat den Testaufruf abgelehnt. Prüfe, ob der Schlüssel zu genau einem Workspace gehört.",
		],
		[
			502,
			"ai-provider-unavailable",
			undefined,
			"Der Anbieter ist gerade nicht erreichbar, der Schlüssel konnte nicht getestet werden.",
		],
	])(
		"names why the test failed (%i %s %s) and keeps the entry",
		async (status, type, reason, message) => {
			await show([first]);
			await refuse(await add(), status, type, { reason });

			expect(readAlerts()).toEqual([
				`${message} Es wurde nichts gespeichert. Deine Eingabe ist noch da.`,
			]);
			expect(readEntry()).toEqual(["Neuer", secret]);
		},
	);

	it("keeps the entry when the server refuses it", async () => {
		await show([]);
		await refuse(await add(), 400, "invalid-request");

		expect(readAlerts()).toEqual([
			"Der Server hat die Eingabe abgelehnt. Es wurde nichts gespeichert. Deine Eingabe ist noch da, bitte prüfe sie.",
		]);
		expect(readEntry()).toEqual(["Neuer", secret]);
	});

	it("reloads after a conflict, keeps the entry and sends it with the current keys once the person decides again", async () => {
		await show([first]);
		await refuse(await add(), 409, "ai-keys-changed");
		await show([second, first]);

		expect(readAlerts()).toEqual([conflicted]);
		expect(readKeys()).toEqual([
			["Anthropic", "Position 1 Zweiter …cd34", "Position 2 Erster …ab12"],
		]);
		expect(readEntry()).toEqual(["Neuer", secret]);

		await click("Speichern");

		expect(readAlerts()).toEqual([]);
		expect(readDialog()?.at(-1)).toBe("3");

		await click("Anlegen");

		expect(expectAddition().request.body.expectedKeyIds).toEqual([
			"id-2",
			"id-1",
		]);
	});

	it("says that nothing is saved when the keys cannot be loaded after a conflict, and that they are current once they are", async () => {
		await show([first]);
		await refuse(await add(), 409, "ai-keys-changed");
		await refuse(expectList(), 503);

		expect(readAlerts()).toEqual([
			outdated,
			"Die Schlüssel wurden inzwischen geändert, der aktuelle Stand konnte aber nicht geladen werden. Es wurde nichts gespeichert.",
		]);

		await click("Schlüssel neu laden");
		await show([second, first]);

		expect(readAlerts()).toEqual([conflicted]);
	});

	it("reports a key as saved when only the answer got lost", async () => {
		await show([first]);
		await loseAnswer(await add());
		await show([first, added]);

		expect(readAlerts()).toEqual([]);
		expect(readTexts("[role=status]")).toEqual([saved]);
		expect(page.querySelector("form")).toBeNull();
	});

	it("does not take a key with the same name and end that was already there for the new one", async () => {
		await show([added]);
		await refuse(await add(), 503);
		await show([added]);

		expect(readAlerts()).toEqual([failed]);
		expect(readEntry()).toEqual(["Neuer", secret]);
	});

	it.each([
		["name", { ...added, name: "Anderer" }],
		["end", { ...added, lastCharacters: "yxwv" }],
	])(
		"does not take a key somebody else has added with another %s for the new one",
		async (_, other) => {
			await show([first]);
			await refuse(await add(), 503);
			await show([first, other]);

			expect(readAlerts()).toEqual([failed]);
			expect(readEntry()).toEqual(["Neuer", secret]);
		},
	);

	it("says that the outcome is unclear when the keys cannot be loaded after a failure, until they are", async () => {
		await show([first]);
		await loseAnswer(await add());
		await loseAnswer(expectList());

		expect(readAlerts()).toEqual([outdated, unclear]);
		expect(readEntry()).toEqual(["Neuer", secret]);

		await click("Schlüssel neu laden");
		await show([first, added]);

		expect(readAlerts()).toEqual([]);
		expect(readKeys()).toEqual([
			["Anthropic", "Position 1 Erster …ab12", "Position 2 Neuer …wxyz"],
		]);
		expect(readEntry()).toEqual(["Neuer", secret]);
	});

	it("locks the entry while it is tested and saved", async () => {
		const readLocks = () => [
			page.querySelector("select")?.disabled,
			...findInputs().map((input) => input.readOnly),
		];
		await show([]);
		const addition = await add();
		await click("Abbrechen");
		await click("Speichern");

		expect(readLocks()).toEqual([true, true, true]);
		expect(readDialog()).toBeNull();

		await refuse(addition, 502, "ai-provider-unavailable");

		expect(readLocks()).toEqual([false, false, false]);
	});

	it("offers no direction in which a key cannot move and no change of the list while a key is entered", async () => {
		await show([first, second, third]);
		const readActions = () =>
			Array.from(page.querySelectorAll("tbody button"), (button) =>
				button.getAttribute("aria-label"),
			);

		expect(readActions()).toEqual([
			"Nach unten: Erster",
			"Entfernen: Erster",
			"Nach oben: Zweiter",
			"Nach unten: Zweiter",
			"Entfernen: Zweiter",
			"Nach oben: Dritter",
			"Entfernen: Dritter",
		]);

		await click("Schlüssel anlegen");

		expect(readActions()).toEqual([]);
	});

	it.each([
		["Nach oben", third, 2, [first, third, second]],
		["Nach unten", first, 2, [second, first, third]],
	])(
		"moves a key after the confirmation and leaves the focus on its button: %s",
		async (direction, moved, position, reordered) => {
			const label = `${direction}: ${moved.name}`;
			await show([first, second, third]);
			const button = findButton(label);
			button.focus();
			await click(label);

			expect(readDialog()?.[0]).toBe("Reihenfolge ändern?");
			expect(readOrders()).toEqual([
				["Erster (…ab12)", "Zweiter (…cd34)", "Dritter (…ef56)"],
				reordered.map(
					({ name, lastCharacters }) => `${name} (…${lastCharacters})`,
				),
			]);

			await click("Verschieben");
			const move = expectMove(moved);

			expect(move.request.body).toEqual({
				position,
				expectedKeyIds: ["id-1", "id-2", "id-3"],
			});
			expect(readTexts("[role=status]")).toEqual([
				"Die Reihenfolge wird gespeichert.",
			]);

			await answer(move, null);
			await show(reordered);

			expect(readTexts("[role=status]")).toEqual([saved]);
			expect(document.activeElement).toBe(button);
		},
	);

	it("moves the focus to the heading when the button that moved the key is gone", async () => {
		await show([first, second]);
		findButton("Nach oben: Zweiter").focus();
		await answer(await moveUp(second), null);
		await show([second, first]);

		expect(document.activeElement).toBe(page.querySelector("h1"));
	});

	it("removes a key after the confirmation", async () => {
		await show([first, second]);
		findButton("Entfernen: Erster").focus();
		await click("Entfernen: Erster");

		expect(readDialog()).toEqual([
			"Schlüssel entfernen?",
			"Erster (…ab12)",
			"Murmli nutzt ihn spätestens nach 2 Minuten nicht mehr. Wieder anlegen lässt er sich nur mit dem ganzen Schlüssel.",
		]);
		expect(findButton("Entfernen").classList).toContain("bg-destructive");

		await click("Entfernen");
		const removal = expectRemoval(first);

		expect(removal.request.body).toEqual({ expectedKeyIds: ["id-1", "id-2"] });
		expect(readTexts("[role=status]")).toEqual([
			"Der Schlüssel wird entfernt.",
		]);

		await answer(removal, null);
		await show([second]);

		expect(readTexts("[role=status]")).toEqual([saved]);
		expect(readKeys()).toEqual([["Anthropic", "Position 1 Zweiter …cd34"]]);
		expect(document.activeElement).toBe(page.querySelector("h1"));
	});

	it("warns before the last key is removed", async () => {
		await show([first]);
		await click("Entfernen: Erster");

		expect(readDialog()?.at(-1)).toBe(
			"Das ist der letzte Schlüssel. Danach kann Murmli die KI nicht nutzen, bis ein neuer angelegt ist.",
		);

		await click("Abbrechen");
	});

	it.each(["Nach oben: Zweiter", "Entfernen: Zweiter"])(
		"sends nothing when the person cancels the confirmation: %s",
		async (label) => {
			await show([first, second]);
			await click(label);
			await click("Abbrechen");

			expect(readDialog()).toBeNull();
			expect(readTexts("[role=status]")).toEqual([]);
		},
	);

	it.each([
		["moved", [second, first], saved],
		["still where it was", [first, second], failed],
	])(
		"compares the order after a failed move: %s",
		async (_, current, message) => {
			await show([first, second]);
			await loseAnswer(await moveUp(second));
			await show(current);

			expect(readTexts("[role=alert], [role=status]")).toEqual([message]);
		},
	);

	it.each([
		["gone", [second], saved],
		["still there", [first, second], failed],
	])(
		"compares the keys after a failed removal: %s",
		async (_, current, message) => {
			await show([first, second]);
			await loseAnswer(await remove(first));
			await show(current);

			expect(readTexts("[role=alert], [role=status]")).toEqual([message]);
		},
	);

	it.each([
		["move", moveUp],
		["removal", remove],
	])(
		"shows the current keys when somebody else was faster than a %s",
		async (_, change) => {
			await show([first, second]);
			await refuse(await change(second), 409, "ai-keys-changed");
			await show([first]);

			expect(readTexts("[role=alert], [role=status]")).toEqual([conflicted]);
			expect(readKeys()).toEqual([["Anthropic", "Position 1 Erster …ab12"]]);
		},
	);

	it("brings the message of a failed change into view", async () => {
		await show([first, second]);
		await loseAnswer(await moveUp(second));
		await show([first, second]);

		expect(scrollIntoView.mock.contexts.map(readText)).toEqual([failed]);
	});

	it("sends no second change while one is running", async () => {
		await show([first, second]);
		const removal = await remove(first);
		await click("Entfernen: Zweiter");
		await click("Nach oben: Zweiter");
		await click("Schlüssel anlegen");

		expect(readDialog()).toBeNull();
		expect(page.querySelector("form")).toBeNull();

		await answer(removal, null);
		await show([second]);
		await click("Schlüssel anlegen");

		expect(page.querySelector("form")).not.toBeNull();
	});

	// The run also fails when a late answer leaves an unhandled error behind
	it("finishes a change after the person has left the page", async () => {
		await show([first, second]);
		const removal = await remove(first);
		fixture.destroy();
		await answer(removal, null);
		await show([second]);

		expect(document.activeElement).toBe(document.body);
	});

	it("leaves no message in the console when the person leaves the page while a key is saved", async () => {
		const warn = vi.spyOn(console, "warn");
		await show([]);
		const addition = await add();
		fixture.destroy();
		await answer(addition, added);
		await show([added]);

		expect(warn).not.toHaveBeenCalled();
	});

	it("says that it loads the keys again, sends nothing twice and reports another failure", async () => {
		await show([first, second]);
		await answer(await remove(first), null);
		await refuse(expectList(), 503);

		expect(readAlerts()).toEqual([outdated]);

		const button = findButton("Schlüssel neu laden");
		button.focus();
		await click("Schlüssel neu laden");
		await click("Schlüssel neu laden");

		expect(readTexts("[role=status]")).toEqual([
			"Die Schlüssel werden neu geladen.",
			saved,
		]);
		expect(readAlerts()).toEqual([]);

		await refuse(expectList(), 503);

		expect(readAlerts()).toEqual([outdated]);
		expect(document.activeElement).toBe(button);

		await click("Schlüssel neu laden");
		await show([second]);

		expect(readKeys()).toEqual([["Anthropic", "Position 1 Zweiter …cd34"]]);
		expect(document.activeElement).toBe(page.querySelector("h1"));
	});
});
