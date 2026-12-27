import { HttpTestingController } from "@angular/common/http/testing";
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
	loseAnswer,
	readAlerts,
	readDialog,
	readHistory,
	readText,
	readTexts,
	refuse,
	settle,
} from "../../../testing/page";
import type {
	AiModelPrice,
	AiModelPriceChange,
	AiModelPriceList,
} from "../ai-model-price";
import { describeState } from "../ai-model-price-value";
import { AiModelPrices } from "./ai-model-prices";

describe("AiModelPrices", () => {
	const pricesUrl = `${apiOrigin}/v1/admin/ai/prices`;
	const older = createPrice("older", "model-a", "2026-03-01", 11, 22);
	const newer = createPrice("newer", "model-a", "2026-03-31", 33.5, 44.25);
	const other = createPrice("other", "model-b", "2026-03-01", 55, 66);
	/** The price `older` after somebody else has corrected it. */
	const foreign = createPrice("older", "model-a", "2026-03-02", 77, 22);
	const kept = "Es wurde nichts gespeichert. Deine Eingabe ist noch da";
	const outdated =
		"Die Preise konnten nicht neu geladen werden. Diese Seite zeigt vielleicht einen alten Stand.";
	const unclear =
		"Es ist unklar, ob der Preis gespeichert wurde. Deine Eingabe ist noch da, bitte versuche es erneut.";
	const gone = `Der Preis wurde inzwischen gelöscht. ${kept}, mit „Speichern“ legst du ihn neu an.`;
	const taken = `Für dieses Modell gibt es ab diesem Tag schon einen Preis. ${kept}, wähle einen anderen Tag oder korrigiere den vorhandenen Preis.`;
	const failed =
		"Das Speichern ist fehlgeschlagen. Deine Eingabe ist noch da, bitte versuche es erneut.";
	// What the helpers read from the page has no no-break spaces either
	const describePrice = ({ state }: AiModelPrice) =>
		describeState(state).replaceAll(/\s+/g, " ");
	const describeConflict = (price: AiModelPrice) =>
		`Der Preis wurde inzwischen geändert, eingetragen ist jetzt „${describePrice(price)}“. ${kept}, entscheide neu.`;
	const configured = "Dieses Modell ist eingestellt.";
	const unanswered = "Mit dieser Kennung hat noch kein Modell geantwortet.";
	let backend: HttpTestingController;
	let fixture: ComponentFixture<AiModelPrices>;
	let page: HTMLElement;

	beforeEach(async () => {
		// The clock of the device says 2020, only the API knows that it is 2026
		vi.useFakeTimers({ now: new Date(2020, 0, 1) });
		TestBed.configureTestingModule({ providers: provideBackend() });
		backend = TestBed.inject(HttpTestingController);
		fixture = TestBed.createComponent(AiModelPrices);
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

	function createPrice(
		id: string,
		model: string,
		validFrom: string,
		inputPerMillionTokens: number,
		outputPerMillionTokens: number,
	): AiModelPrice {
		return {
			id,
			model,
			state: { validFrom, inputPerMillionTokens, outputPerMillionTokens },
		};
	}

	const createList = (
		prices: AiModelPrice[],
		changes: AiModelPriceChange[] = [],
		answeredModels: string[] = [],
		configuredModels: string[] = ["model-a"],
	): AiModelPriceList => ({
		prices,
		changes,
		answeredModels,
		configuredModels,
	});

	const createCreation = ({
		model,
		state,
	}: AiModelPrice): AiModelPriceChange => ({
		model,
		oldState: null,
		newState: state,
		changedAt: new Date(2026, 1, 3, 4, 5).getTime(),
		changedBy: "Erika Beispiel",
	});

	const expectList = () => backend.expectOne({ method: "GET", url: pricesUrl });

	const showList = (...list: Parameters<typeof createList>) =>
		answer(expectList(), createList(...list));

	const expectToday = () => backend.expectOne(`${apiOrigin}/v1/admin/ai/usage`);

	async function show(...list: Parameters<typeof createList>): Promise<void> {
		await answer(expectToday(), { from: "2026-03-01", to: "2026-03-30" });
		await showList(...list);
	}

	const expectAddition = () =>
		backend.expectOne({ method: "POST", url: pricesUrl });

	const expectCorrection = ({ id }: AiModelPrice) =>
		backend.expectOne({ method: "PUT", url: `${pricesUrl}/${id}` });

	const expectDeletion = ({ id }: AiModelPrice) =>
		backend.expectOne({ method: "DELETE", url: `${pricesUrl}/${id}` });

	const findInputs = () =>
		Array.from(page.querySelectorAll<HTMLInputElement>("form input"));

	async function enter(...values: string[]): Promise<void> {
		findInputs().forEach((input, index) => {
			fill(input, values[index]);
		});
		await settle();
	}

	const readEntry = () => findInputs().map((input) => input.value);

	/** The label of each group, followed by the models it offers. */
	const readModelGroups = () =>
		Array.from(page.querySelectorAll("form fieldset"), (group) => [
			...readTexts(`[id="${group.getAttribute("aria-labelledby")}"]`),
			...readTexts("button", group),
		]);

	const readPrices = () =>
		Array.from(page.querySelectorAll("app-ai-model-price-group"), (group) => [
			readText(group.querySelectorAll("h2")[0]),
			...Array.from(group.querySelectorAll("tr:has([scope=row])"), (price) =>
				readTexts("[scope=row], [scope=row] ~ td:not(:last-child)", price).join(
					" ",
				),
			),
		]);

	async function addPrice(...entry: string[]): Promise<void> {
		await click("Preis anlegen");
		await enter(...entry);
		await click("Speichern");
	}

	async function correct(label: string, ...entry: string[]): Promise<void> {
		await click(`Korrigieren: ${label}`);
		await enter(...entry);
		await click("Speichern");
	}

	const readGroupMessages = () =>
		readTexts(
			"app-ai-model-price-group [role=alert], app-ai-model-price-group [role=status]",
		);

	/** Loads the list again without the person asking for it. */
	async function deleteOther(
		...list: Parameters<typeof createList>
	): Promise<void> {
		await click("Löschen: model-b ab 01.03.2026");
		await click("Löschen");
		await answer(expectDeletion(other), null);
		await showList(...list);
	}

	describe("when the prices cannot be loaded after a correction", () => {
		const entry = ["2026-03-31", "12", "22"];
		const stored = createPrice("older", "model-a", "2026-03-31", 12, 22);
		const changes = [createCreation(older), createCreation(other)];

		async function startCorrection(...prices: AiModelPrice[]): Promise<void> {
			await show([...prices, other], changes);
			await correct("model-a ab 01.03.2026", ...entry);
		}

		// The day is taken on the page, so the entry is compared with the database first
		async function failToCompare(): Promise<void> {
			await startCorrection(newer, older);
			await refuse(expectList(), 503);
		}

		async function failAfterConflict(): Promise<void> {
			await startCorrection(older);
			await click("Korrigieren");
			await refuse(expectCorrection(older), 409, "ai-model-price-changed");
			await refuse(expectList(), 503);
		}

		async function loseOutcome(): Promise<void> {
			await startCorrection(older);
			await click("Korrigieren");
			await loseAnswer(expectCorrection(older));
			await loseAnswer(expectList());
		}

		async function failOnTakenDay(): Promise<void> {
			await startCorrection(older);
			await click("Korrigieren");
			await refuse(expectCorrection(older), 409, "ai-model-price-exists");
			await refuse(expectList(), 503);
		}

		async function reload(...prices: AiModelPrice[]): Promise<void> {
			await click("Preise neu laden");
			await showList(prices, changes);
		}

		const notLoaded = `Die aktuellen Preise konnten nicht geladen werden. ${kept}, bitte versuche es erneut.`;
		const conflictNotLoaded = `Der Preis wurde inzwischen geändert oder gelöscht, der aktuelle Stand konnte aber nicht geladen werden. ${kept}, bitte versuche es erneut.`;

		it.each([
			["not compared, same", failToCompare, notLoaded, older, []],
			["not compared, changed", failToCompare, notLoaded, foreign, []],
			["not compared, deleted", failToCompare, notLoaded, null, []],
			["conflict, same", failAfterConflict, conflictNotLoaded, older, []],
			[
				"conflict, changed",
				failAfterConflict,
				conflictNotLoaded,
				foreign,
				[describeConflict(foreign)],
			],
			["conflict, deleted", failAfterConflict, conflictNotLoaded, null, [gone]],
			["unclear, same", loseOutcome, unclear, older, []],
			["unclear, changed", loseOutcome, unclear, foreign, []],
			["unclear, deleted", loseOutcome, unclear, null, [gone]],
			["day free again, same", failOnTakenDay, taken, older, []],
			["day free again, changed", failOnTakenDay, taken, foreign, []],
			["day free again, deleted", failOnTakenDay, taken, null, []],
		])(
			"corrects the message once the person has loaded them again and builds on the price that is there: %s",
			async (_, fail, failure, current, alerts) => {
				await fail();

				expect(readAlerts()).toEqual([outdated, failure]);

				await reload(...(current ? [current] : []));

				expect(readAlerts()).toEqual(alerts);
				expect(readEntry()).toEqual(entry);

				await click("Speichern");

				expect(readDialog()?.[2]).toBe(
					current ? describePrice(current) : "ab diesem Tag kein eigener Preis",
				);

				if (current) {
					await click("Korrigieren");

					expect(expectCorrection(older).request.body).toEqual({
						state: stored.state,
						expectedState: current.state,
					});
				} else {
					await click("Anlegen");

					expect(expectAddition().request.body).toEqual({
						model: "model-a",
						state: stored.state,
					});
				}
			},
		);

		it.each([
			["the person has loaded them again", () => reload(stored, other)],
			["another change has", () => deleteOther([stored], changes)],
		])(
			"finds out that the price was stored after all once %s",
			async (_, loadAgain) => {
				await loseOutcome();
				await loadAgain();

				expect(readAlerts()).toEqual([]);
				expect(readEntry()).toEqual(entry);

				await click("Speichern");
				await showList([stored], changes);

				expect(readAlerts()).toEqual([
					"Dieser Preis ist schon so eingetragen.",
				]);
			},
		);

		it.each([
			["not compared", failToCompare, foreign, describeConflict(foreign)],
			["not compared", failToCompare, null, gone],
			["unclear", loseOutcome, foreign, describeConflict(foreign)],
			["unclear", loseOutcome, null, gone],
			["day free again", failOnTakenDay, foreign, describeConflict(foreign)],
			["day free again", failOnTakenDay, null, gone],
		])(
			"names a price of somebody else that only another change has loaded: %s",
			async (_, fail, current, message) => {
				await fail();
				await deleteOther(current ? [current] : [], changes);

				expect(readAlerts()).toEqual([message]);
			},
		);

		it("still says that the day has a price when the person has loaded them again and it is there", async () => {
			await failOnTakenDay();
			await reload(newer, older);

			expect(readAlerts()).toEqual([taken]);
		});

		it("takes the lost change of the person for no change of somebody else after the entry was edited", async () => {
			await loseOutcome();
			await enter("2026-03-31", "13", "22");
			await deleteOther([stored], changes);

			expect(readAlerts()).toEqual([]);

			await click("Speichern");

			expect(readDialog()?.[2]).toBe(describePrice(stored));
		});

		it("keeps the price it builds on when another change loads the list once more", async () => {
			await loseOutcome();
			await reload(foreign, other);
			await deleteOther([older], changes);

			expect(readAlerts()).toEqual([]);

			await click("Speichern");
			await click("Korrigieren");

			expect(expectCorrection(older).request.body.expectedState).toEqual(
				foreign.state,
			);
		});
	});

	it("groups the prices by model and marks the one valid on the day the server calls today", async () => {
		const current = createPrice("current", "model-b", "2026-03-30", 55, 66);
		const future = createPrice("future", "model-c", "2026-04-01", 77, 88);
		await show([newer, older, current, future]);

		expect(readPrices()).toEqual([
			[
				"model-a",
				"Ab 31.03.2026 Input 33,50 $ Output 44,25 $",
				"Ab 01.03.2026 Gilt heute Input 11,00 $ Output 22,00 $",
			],
			["model-b", "Ab 30.03.2026 Gilt heute Input 55,00 $ Output 66,00 $"],
			["model-c", "Ab 01.04.2026 Input 77,00 $ Output 88,00 $"],
		]);
		expect(
			Array.from(page.querySelectorAll("table"), (table) =>
				readTexts(`#${table.getAttribute("aria-labelledby")}`),
			),
		).toEqual([["model-a"], ["model-b"], ["model-c"]]);
	});

	it("marks no price and offers a retry when the day of the server cannot be loaded", async () => {
		await refuse(expectToday(), 503);
		await showList([older]);

		expect(readAlerts()).toEqual([
			"Welcher Preis heute gilt, konnte nicht geladen werden.",
		]);
		expect(page.textContent).not.toContain("Gilt heute");

		await click("Heutigen Tag erneut laden");
		await answer(expectToday(), { from: "2026-03-01", to: "2026-03-30" });

		expect(readPrices()).toEqual([
			["model-a", "Ab 01.03.2026 Gilt heute Input 11,00 $ Output 22,00 $"],
		]);
	});

	it("says that it loads the day of the server again, sends nothing twice and reports another failure", async () => {
		await refuse(expectToday(), 503);
		await showList([older]);
		const button = findButton("Heutigen Tag erneut laden");
		button.focus();
		await click("Heutigen Tag erneut laden");
		await click("Heutigen Tag erneut laden");

		expect(readTexts("[role=status]")).toEqual([
			"Der heutige Tag wird geladen.",
		]);
		expect(readAlerts()).toEqual([]);

		await refuse(expectToday(), 503);

		expect(readTexts("[role=status]")).toEqual([]);
		expect(readAlerts()).toEqual([
			"Welcher Preis heute gilt, konnte nicht geladen werden.",
		]);
		expect(document.activeElement).toBe(button);

		await click("Heutigen Tag erneut laden");
		await answer(expectToday(), { from: "2026-03-01", to: "2026-03-30" });

		expect(document.activeElement).toBe(page.querySelector("h1"));
	});

	it("offers a retry when the prices cannot be loaded", async () => {
		await answer(expectToday(), { from: "2026-03-01", to: "2026-03-30" });
		await refuse(expectList(), 503);

		expect(readAlerts()).toEqual(["Die Preise konnten nicht geladen werden."]);

		await click("Erneut versuchen");
		await showList([]);

		expect(page.textContent).toContain("Noch kein Preis eingetragen.");
	});

	it("shows the history of each model, also of one without a price", async () => {
		await show(
			[older],
			[
				{
					model: "model-gone",
					oldState: newer.state,
					newState: null,
					changedAt: new Date(2026, 2, 5, 18, 30).getTime(),
					changedBy: null,
				},
				{
					...createCreation(older),
					oldState: newer.state,
				},
				{ ...createCreation(newer), model: "model-gone" },
			],
		);

		expect(page.textContent).toContain("Kein Preis eingetragen.");

		await click("Verlauf: model-gone");

		expect(readHistory()).toEqual([
			[
				"05.03.2026, 18:30 Uhr, Gelöschtes Konto",
				"Gelöscht",
				"ab 31.03.2026: Input 33,50 $, Output 44,25 $ je Million Tokens",
				"kein Preis",
			],
			[
				"03.02.2026, 04:05 Uhr, Erika Beispiel",
				"Angelegt",
				"kein Preis",
				"ab 31.03.2026: Input 33,50 $, Output 44,25 $ je Million Tokens",
			],
		]);

		await click("Verlauf: model-gone");
		await click("Verlauf: model-a");

		expect(readHistory()).toEqual([
			[
				"03.02.2026, 04:05 Uhr, Erika Beispiel",
				"Korrigiert",
				"ab 31.03.2026: Input 33,50 $, Output 44,25 $ je Million Tokens",
				"ab 01.03.2026: Input 11,00 $, Output 22,00 $ je Million Tokens",
			],
		]);
	});

	it("starts a new price with the only configured model and replaces it by a chosen one that has answered", async () => {
		await show([], [], ["model-b", "model-c"]);
		await click("Preis anlegen");

		expect(readEntry()).toEqual(["model-a", "", "", ""]);
		expect(page.textContent).toContain(configured);
		expect(page.textContent).toContain(unanswered);

		await click("Als Modell eintragen: model-c");

		expect(readEntry()).toEqual(["model-c", "", "", ""]);
		expect(page.textContent).not.toContain(configured);
		expect(page.textContent).not.toContain(unanswered);
	});

	it("starts a new price without a model when several are configured and offers each of them", async () => {
		await show([], [], ["model-b", "model-c"], ["model-a", "model-b"]);
		await click("Preis anlegen");

		expect(readEntry()).toEqual(["", "", "", ""]);
		expect(page.textContent).not.toContain(configured);
		expect(readModelGroups()).toEqual([
			["Eingestellt sind:", "model-a", "model-b"],
			["Schon geantwortet haben:", "model-b", "model-c"],
		]);

		await click("Als Modell eintragen: model-b");

		expect(readEntry()).toEqual(["model-b", "", "", ""]);
		expect(page.textContent).toContain(configured);
	});

	it("starts a new price without a model when none is configured", async () => {
		await show([], [], ["model-b"], []);
		await click("Preis anlegen");

		expect(readEntry()).toEqual(["", "", "", ""]);
		expect(readModelGroups()).toEqual([
			["Schon geantwortet haben:", "model-b"],
		]);
	});

	it("creates a price after the confirmation", async () => {
		await show([]);
		await addPrice(" model-new ", "2026-03-01", "0,7", "12,345678");

		expect(readDialog()).toEqual([
			"Preis anlegen?",
			"model-new",
			"ab diesem Tag kein eigener Preis",
			"ab 01.03.2026: Input 0,70 $, Output 12,345678 $ je Million Tokens",
		]);

		await click("Anlegen");
		const addition = expectAddition();

		expect(JSON.stringify(addition.request.body)).toBe(
			'{"model":"model-new","state":{"validFrom":"2026-03-01","inputPerMillionTokens":0.7,"outputPerMillionTokens":12.345678}}',
		);

		const created = createPrice(
			"new",
			"model-new",
			"2026-03-01",
			0.7,
			12.345678,
		);
		await answer(addition, created);
		await showList([created], [createCreation(created)]);

		expect(readTexts("[role=status]")).toEqual(["Der Preis ist angelegt."]);
		expect(readPrices()).toEqual([
			["model-new", "Ab 01.03.2026 Gilt heute Input 0,70 $ Output 12,345678 $"],
		]);
		expect(page.querySelector("form")).toBeNull();
		expect(document.activeElement).toBe(findButton("Preis anlegen"));

		await click("Verlauf: model-new");

		expect(readHistory()).toHaveLength(1);
	});

	it("sends nothing when the person cancels the confirmation", async () => {
		await show([]);
		await addPrice("model-a", "2026-03-01", "77", "88");
		await click("Abbrechen");

		expect(readDialog()).toBeNull();
		expect(readEntry()).toEqual(["model-a", "2026-03-01", "77", "88"]);
	});

	it("opens one confirmation when its button is pressed twice and frees the page after Escape", async () => {
		const root = document.createElement("app-root");
		document.body.append(root);
		onTestFinished(() => root.remove());
		await show([older]);
		const button = findButton("Löschen: model-a ab 01.03.2026");
		button.click();
		button.click();
		await settle();

		expect(document.querySelectorAll("[role=dialog]")).toHaveLength(1);

		findDialog()?.dispatchEvent(
			new KeyboardEvent("keydown", { bubbles: true, key: "Escape" }),
		);
		await settle();

		expect(findDialog()).toBeNull();
		expect(root.hasAttribute("inert")).toBe(false);
	});

	it("explains every field it cannot read and focuses the first", async () => {
		await show([]);
		await addPrice("model-a", "", "-1", "0,1234567");

		expect(readAlerts()).toEqual([
			"Gib den Tag an, ab dem der Preis gilt, das Jahr mit vier Stellen.",
			"Der Betrag darf nicht negativ sein.",
			"Der Betrag darf höchstens sechs Nachkommastellen haben.",
		]);
		expect(readDialog()).toBeNull();
		expect(document.activeElement).toBe(findInputs()[1]);

		await enter(" ", "2026-03-01", "", "1.234");

		expect(readAlerts()).toEqual([
			"Gib ein Modell ein.",
			"Gib einen Betrag als Zahl ein, mit Komma vor den Nachkommastellen.",
			"Der Punkt ist hier nicht eindeutig. Gib den Betrag mit Komma und ohne Punkt ein.",
		]);
	});

	it("takes a typed comma but no letter in both amounts", async () => {
		await show([]);
		await click("Preis anlegen");
		const amounts = findInputs().slice(2);

		expect(amounts.map((input) => accepts(input, ","))).toEqual([true, true]);
		expect(amounts.map((input) => accepts(input, "a"))).toEqual([false, false]);
	});

	it("explains model and amounts as soon as they are invalid, an incomplete day only after the submit, and withdraws the messages once they are valid", async () => {
		await show([]);
		await click("Preis anlegen");

		expect(readAlerts()).toEqual([]);

		// What the browser reports in the middle of typing the year
		await enter(" ", "0026-03-01", "viel", "1.234");

		expect(readAlerts()).toEqual([
			"Gib ein Modell ein.",
			"Gib einen Betrag als Zahl ein, mit Komma vor den Nachkommastellen.",
			"Der Punkt ist hier nicht eindeutig. Gib den Betrag mit Komma und ohne Punkt ein.",
		]);

		await enter("model-a", "2026-03-01", "12,", "1234");

		expect(readAlerts()).toEqual([]);
	});

	it("corrects a price with the state the person saw", async () => {
		await show([newer, older]);
		await click("Korrigieren: model-a ab 31.03.2026");

		expect(readEntry()).toEqual(["2026-03-31", "33,5", "44,25"]);
		expect(readTexts("tbody button")).toEqual([]);

		await enter("2026-03-15", "33,5", "50");
		await click("Speichern");

		expect(readDialog()).toEqual([
			"Preis korrigieren?",
			"model-a",
			"ab 31.03.2026: Input 33,50 $, Output 44,25 $ je Million Tokens",
			"ab 15.03.2026: Input 33,50 $, Output 50,00 $ je Million Tokens",
		]);

		await click("Korrigieren");
		const correction = expectCorrection(newer);

		expect(correction.request.body).toEqual({
			state: {
				validFrom: "2026-03-15",
				inputPerMillionTokens: 33.5,
				outputPerMillionTokens: 50,
			},
			expectedState: newer.state,
		});

		const corrected = createPrice("newer", "model-a", "2026-03-15", 33.5, 50);
		await answer(correction, corrected);
		await showList([corrected, older]);

		expect(readTexts("[role=status]")).toEqual(["Der Preis ist gespeichert."]);
		expect(readPrices()).toEqual([
			[
				"model-a",
				"Ab 15.03.2026 Gilt heute Input 33,50 $ Output 50,00 $",
				"Ab 01.03.2026 Input 11,00 $ Output 22,00 $",
			],
		]);
		expect(document.activeElement).toBe(page.querySelector("h2"));
	});

	it("reloads after a conflict, keeps the entry and sends it with the current state once the person decides again", async () => {
		await show([older]);
		await correct("model-a ab 01.03.2026", "2026-03-01", "12", "22");
		await click("Korrigieren");
		await refuse(expectCorrection(older), 409, "ai-model-price-changed");
		const changed = createPrice("older", "model-a", "2026-03-02", 77, 22);
		await showList([changed]);

		expect(readAlerts()).toEqual([
			`Der Preis wurde inzwischen geändert, eingetragen ist jetzt „ab 02.03.2026: Input 77,00 $, Output 22,00 $ je Million Tokens“. ${kept}, entscheide neu.`,
		]);
		expect(readPrices()).toEqual([
			["model-a", "Ab 02.03.2026 Gilt heute Input 77,00 $ Output 22,00 $"],
		]);
		expect(readEntry()).toEqual(["2026-03-01", "12", "22"]);

		await click("Speichern");

		expect(readDialog()?.[2]).toBe(
			"ab 02.03.2026: Input 77,00 $, Output 22,00 $ je Million Tokens",
		);

		await click("Korrigieren");

		expect(expectCorrection(older).request.body.expectedState).toEqual(
			changed.state,
		);
	});

	it.each([
		[404, "ai-model-price-not-found"],
		[409, "ai-model-price-changed"],
	])(
		"keeps the entry of a price deleted meanwhile (%i %s) and creates it anew",
		async (status, type) => {
			await show([older], [createCreation(older)]);
			await correct("model-a ab 01.03.2026", "2026-03-01", "12", "22");
			await click("Korrigieren");
			await refuse(expectCorrection(older), status, type);
			await showList([], [createCreation(older)]);

			expect(readAlerts()).toEqual([
				`Der Preis wurde inzwischen gelöscht. ${kept}, mit „Speichern“ legst du ihn neu an.`,
			]);
			expect(readEntry()).toEqual(["2026-03-01", "12", "22"]);

			await click("Speichern");

			expect(readDialog()?.[0]).toBe("Preis anlegen?");

			await click("Anlegen");

			expect(expectAddition().request.body).toEqual({
				model: "model-a",
				state: { ...older.state, inputPerMillionTokens: 12 },
			});
		},
	);

	it("says that the day already has a price somebody else created", async () => {
		await show([]);
		await addPrice("model-a", "2026-03-01", "77", "88");
		await click("Anlegen");
		await refuse(expectAddition(), 409, "ai-model-price-exists");
		await showList([older]);

		expect(readAlerts()).toEqual([taken]);
		expect(readPrices()).toEqual([
			["model-a", "Ab 01.03.2026 Gilt heute Input 11,00 $ Output 22,00 $"],
		]);
		expect(readEntry()).toEqual(["model-a", "2026-03-01", "77", "88"]);
	});

	it("only says that saving failed when the price that took the day is gone again", async () => {
		await show([]);
		await addPrice("model-a", "2026-03-01", "77", "88");
		await click("Anlegen");
		await refuse(expectAddition(), 409, "ai-model-price-exists");
		await showList([]);

		expect(readAlerts()).toEqual([failed]);
	});

	it("withdraws the message about a taken day once the person has deleted the price that took it", async () => {
		await show([other]);
		await addPrice("model-b", "2026-03-01", "77", "88");
		await showList([other]);

		expect(readAlerts()).toEqual([taken]);

		await deleteOther([]);

		expect(readAlerts()).toEqual([]);
		expect(readEntry()).toEqual(["model-b", "2026-03-01", "77", "88"]);
	});

	it("refuses a day with a price on the page only after comparing it with the database", async () => {
		await show([newer, older]);
		await correct("model-a ab 31.03.2026", "2026-03-01", "77", "88");

		expect(readDialog()).toBeNull();
		expect(readAlerts()).toEqual([]);

		await showList([newer, older]);

		expect(readAlerts()[0]).toContain(
			"Für dieses Modell gibt es ab diesem Tag schon einen Preis.",
		);

		await click("Speichern");
		await showList([newer]);

		expect(readAlerts()).toEqual([]);
		expect(readDialog()?.[0]).toBe("Preis korrigieren?");
	});

	it("locks the entry while it compares it with the database", async () => {
		const readLocks = () => findInputs().map((input) => input.readOnly);
		await show([older], [], ["model-b"]);
		await addPrice("model-a", "2026-03-01", "77", "88");
		await click("Als Modell eintragen: model-b");

		expect(readEntry()[0]).toBe("model-a");
		expect(readLocks()).toEqual([true, true, true, true]);

		await showList([]);

		expect(readDialog()?.[0]).toBe("Preis anlegen?");
		expect(readLocks()).toEqual([false, false, false, false]);
	});

	it("keeps the editor open when the person cancels while it compares the entry with the database or saves it", async () => {
		const entry = ["model-a", "2026-03-01", "77", "88"];
		await show([older]);
		await addPrice(...entry);
		await click("Abbrechen");

		expect(readEntry()).toEqual(entry);

		await showList([]);
		await click("Anlegen");
		await click("Abbrechen");

		expect(readEntry()).toEqual(entry);
		expectAddition();
	});

	it("says that nothing changed only after comparing it with the database", async () => {
		await show([older]);
		await click("Korrigieren: model-a ab 01.03.2026");
		await click("Speichern");
		await showList([older]);

		expect(readAlerts()).toEqual(["Dieser Preis ist schon so eingetragen."]);

		await click("Speichern");
		await showList([createPrice("older", "model-a", "2026-03-01", 77, 22)]);

		expect(readAlerts()[0]).toContain("Der Preis wurde inzwischen geändert");
		expect(readEntry()).toEqual(["2026-03-01", "11", "22"]);
	});

	it("no longer says that the price is stored like that once the loaded list shows another state", async () => {
		await show([older, other]);
		await correct("model-a ab 01.03.2026", "2026-03-01", "11", "22");
		await showList([older, other]);
		await click("Löschen: model-b ab 01.03.2026");
		await click("Löschen");
		await answer(expectDeletion(other), null);
		await refuse(expectList(), 503);

		expect(readAlerts()).toEqual([
			outdated,
			"Dieser Preis ist schon so eingetragen.",
		]);

		await click("Preise neu laden");
		await showList([foreign]);

		expect(readAlerts()).toEqual([describeConflict(foreign)]);
	});

	it("keeps the entry when the server refuses it", async () => {
		await show([]);
		await addPrice("model-a", "2026-03-01", "123456789", "2");
		await click("Anlegen");
		await refuse(expectAddition(), 400, "invalid-request");

		expect(readAlerts()).toEqual([
			`Der Server hat die Eingabe abgelehnt, etwa weil ein Betrag zu groß oder das Modell zu lang ist. ${kept}, bitte prüfe sie.`,
		]);
		expect(readEntry()).toEqual(["model-a", "2026-03-01", "123456789", "2"]);
	});

	it("keeps the entry after a failure", async () => {
		await show([]);
		await addPrice("model-a", "2026-03-01", "77", "88");
		await click("Anlegen");
		await refuse(expectAddition(), 503);
		await showList([]);

		expect(readAlerts()).toEqual([failed]);
		expect(readEntry()).toEqual(["model-a", "2026-03-01", "77", "88"]);
	});

	it("reports the price as saved when only the answer got lost", async () => {
		await show([]);
		await addPrice("model-a", "2026-03-01", "11", "22");
		await click("Anlegen");
		await loseAnswer(expectAddition());
		await showList([older]);

		expect(readAlerts()).toEqual([]);
		expect(readTexts("[role=status]")).toEqual(["Der Preis ist angelegt."]);
	});

	it("says that the outcome of a new price is unclear until the prices are loaded, and then that the day has one", async () => {
		const entry = ["model-a", "2026-03-01", "11", "22"];
		await show([]);
		await addPrice(...entry);
		await click("Anlegen");
		await loseAnswer(expectAddition());
		await loseAnswer(expectList());

		expect(readAlerts()).toEqual([outdated, unclear]);

		await click("Preise neu laden");
		await showList([older]);

		expect(readAlerts()).toEqual([]);
		expect(readEntry()).toEqual(entry);

		await click("Speichern");
		await showList([older]);

		expect(readAlerts()[0]).toContain(
			"Für dieses Modell gibt es ab diesem Tag schon einen Preis.",
		);
	});

	it("follows the price of a conflict when another change loads the list again", async () => {
		const third = createPrice("third", "model-c", "2026-03-01", 55, 66);
		const changes = [older, other, third].map(createCreation);
		await show([older, other, third], changes);
		await correct("model-a ab 01.03.2026", "2026-03-01", "12", "22");
		await click("Korrigieren");
		await refuse(expectCorrection(older), 409, "ai-model-price-changed");
		await showList([foreign, other, third], changes);
		const latest = createPrice("older", "model-a", "2026-03-03", 78, 22);
		await deleteOther([latest, third], changes);

		expect(readAlerts()).toEqual([describeConflict(latest)]);

		await click("Löschen: model-c ab 01.03.2026");
		await click("Löschen");
		await answer(expectDeletion(third), null);
		await showList([], changes);

		expect(readAlerts()).toEqual([gone]);
	});

	it("sends the state the person saw although another change has loaded a newer one", async () => {
		await show([older, other]);
		await click("Korrigieren: model-a ab 01.03.2026");
		await enter("2026-03-01", "12", "22");
		await deleteOther([foreign]);

		expect(readAlerts()).toEqual([]);

		await click("Speichern");
		await click("Korrigieren");

		expect(expectCorrection(older).request.body.expectedState).toEqual(
			older.state,
		);
	});

	it("says that it loads the prices again, sends nothing twice and reports another failure", async () => {
		await show([older]);
		await addPrice("model-a", "2026-03-01", "77", "88");
		await refuse(expectList(), 503);
		await click("Speichern");

		expect(readTexts("[role=status]")).toEqual([
			"Die aktuellen Preise werden geladen.",
		]);
		expect(readAlerts()).toEqual([outdated]);

		await refuse(expectList(), 503);
		const button = findButton("Preise neu laden");
		button.focus();
		await click("Preise neu laden");
		await click("Preise neu laden");

		expect(readTexts("[role=status]")).toEqual([
			"Die Preise werden neu geladen.",
		]);
		expect(readAlerts()).not.toContain(outdated);

		await refuse(expectList(), 503);

		expect(readTexts("[role=status]")).toEqual([]);
		expect(readAlerts()).toContain(outdated);
		expect(document.activeElement).toBe(button);

		await click("Preise neu laden");
		await showList([older]);

		expect(document.activeElement).toBe(page.querySelector("h1"));
	});

	it("deletes a price just created after a warning and keeps the history of its model", async () => {
		await show([]);
		await addPrice("model-a", "2026-03-01", "11", "22");
		await click("Anlegen");
		await answer(expectAddition(), older);
		await showList([older], [createCreation(older)]);
		findButton("Löschen: model-a ab 01.03.2026").focus();
		await click("Löschen: model-a ab 01.03.2026");

		expect(readDialog()).toEqual([
			"Preis löschen?",
			"model-a",
			"ab 01.03.2026: Input 11,00 $, Output 22,00 $ je Million Tokens",
			"kein Preis",
			"An den Tagen, an denen dieser Preis galt, rechnet die Auswertung danach mit dem älteren Preis dieses Modells. Gibt es keinen, sind die Kosten dieser Tage unvollständig.",
		]);
		expect(findButton("Löschen").classList.contains("bg-destructive")).toBe(
			true,
		);

		await click("Löschen");
		const deletion = expectDeletion(older);

		expect(deletion.request.body).toEqual({ expectedState: older.state });

		await answer(deletion, null);
		await showList(
			[],
			[
				{ ...createCreation(older), oldState: older.state, newState: null },
				createCreation(older),
			],
		);

		expect(readTexts("[role=status]")).toEqual([
			"Der Preis ab 01.03.2026 ist gelöscht.",
		]);
		expect(readPrices()).toEqual([["model-a"]]);
		expect(document.activeElement).toBe(page.querySelector("h2"));

		await click("Verlauf: model-a");

		expect(readHistory().map(([, action]) => action)).toEqual([
			"Gelöscht",
			"Angelegt",
		]);
	});

	it("never brings back an older list after two changes at the same time", async () => {
		await show([older, other], [createCreation(older), createCreation(other)]);
		for (const { model } of [older, other]) {
			await click(`Löschen: ${model} ab 01.03.2026`);
			await click("Löschen");
		}
		await answer(expectDeletion(older), null);
		const firstList = expectList();
		await answer(expectDeletion(other), null);
		backend.expectNone({ method: "GET", url: pricesUrl });
		await answer(firstList, createList([other], [createCreation(older)]));
		await showList([], [createCreation(older), createCreation(other)]);

		expect(readPrices()).toEqual([["model-a"], ["model-b"]]);
	});

	it.each([
		[
			[createPrice("older", "model-a", "2026-03-01", 77, 22)],
			"Der Preis ab 01.03.2026 wurde inzwischen geändert und deshalb nicht gelöscht. Hier steht jetzt der aktuelle Stand, entscheide neu.",
		],
		[
			[older],
			"Das Löschen des Preises ab 01.03.2026 ist fehlgeschlagen, bitte versuche es erneut.",
		],
		[[], "Der Preis ab 01.03.2026 ist gelöscht."],
	])(
		"compares the database after a failed deletion: %j",
		async (current, message) => {
			await show([older], [createCreation(older)]);
			await click("Löschen: model-a ab 01.03.2026");
			await click("Löschen");
			await refuse(expectDeletion(older), 409, "ai-model-price-changed");
			await showList(current, [createCreation(older)]);

			expect(readGroupMessages()).toEqual([message]);
		},
	);

	it.each([
		["gone", [], ["Der Preis ab 01.03.2026 ist gelöscht."]],
		["still there", [older], []],
	])(
		"says that the outcome of a deletion is unclear until the prices are loaded: %s",
		async (_, current, messages) => {
			const changes = [createCreation(older), createCreation(other)];
			await show([older, other], changes);
			await click("Löschen: model-a ab 01.03.2026");
			await click("Löschen");
			await loseAnswer(expectDeletion(older));
			await loseAnswer(expectList());

			expect(readGroupMessages()).toEqual([
				"Es ist unklar, ob der Preis ab 01.03.2026 gelöscht wurde.",
			]);

			await click("Preise neu laden");
			await showList([...current, other], changes);

			expect(readGroupMessages()).toEqual(messages);

			await click("Löschen: model-b ab 01.03.2026");
			await click("Löschen");
			await answer(expectDeletion(other), null);
			await refuse(expectList(), 503);

			expect(readGroupMessages()).toEqual([
				...messages,
				"Der Preis ab 01.03.2026 ist gelöscht.",
			]);
		},
	);

	// The run also fails when a late answer leaves an unhandled error behind
	it.each([
		[
			"saved",
			async () => {
				await correct("model-a ab 01.03.2026", "2026-03-01", "12", "22");
				await click("Korrigieren");
				return expectCorrection(older);
			},
		],
		[
			"deleted",
			async () => {
				await click("Löschen: model-a ab 01.03.2026");
				await click("Löschen");
				return expectDeletion(older);
			},
		],
	])(
		"leaves no message in the console when the person leaves the page while a price is %s",
		async (_, change) => {
			const warn = vi.spyOn(console, "warn");
			const error = vi.spyOn(console, "error");
			await show([older]);
			const request = await change();
			fixture.destroy();
			await answer(request, null);
			await showList([]);

			expect(warn).not.toHaveBeenCalled();
			expect(error).not.toHaveBeenCalled();
		},
	);
});
