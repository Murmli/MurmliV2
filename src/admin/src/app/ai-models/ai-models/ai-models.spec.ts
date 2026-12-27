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
import type {
	AiActionModel,
	AiActionModelChange,
	AiModelChoice,
	AiModelList,
} from "../ai-model";
import { AiModels } from "./ai-models";

describe("AiModels", () => {
	const modelsUrl = `${apiOrigin}/v1/admin/ai/models`;
	const title = "Bereinigen eines rohen Eintrags";
	const former = createChoice("example-model");
	const wanted = createChoice("example-model-new");
	const foreign = createChoice("example-model-foreign");
	const refining = createAction(former);
	const refiningAnew = createAction(wanted);
	const other: AiActionModel = { actionKind: "otherAction", model: former };
	const saved =
		"Gespeichert. Die Änderung gilt spätestens nach 2 Minuten überall.";
	const failed = "Das Speichern ist fehlgeschlagen. Bitte versuche es erneut.";
	const conflicted =
		"Das Modell wurde inzwischen geändert, jetzt gilt example-model-foreign (Anthropic). Es wurde nichts gespeichert. Deine Eingabe ist noch da, entscheide neu.";
	const unclear =
		"Es ist unklar, ob die Änderung gespeichert wurde. Lade die Modelle neu, bevor du es noch einmal versuchst.";
	const outdated =
		"Die Modelle konnten nicht neu geladen werden. Diese Seite zeigt vielleicht einen alten Stand.";
	const scrollIntoView = vi.fn<(this: Element) => void>();
	let backend: HttpTestingController;
	let fixture: ComponentFixture<AiModels>;
	let page: HTMLElement;

	beforeEach(async () => {
		vi.useFakeTimers();
		// Missing in jsdom
		Element.prototype.scrollIntoView = scrollIntoView.mockClear();
		TestBed.configureTestingModule({ providers: provideBackend() });
		backend = TestBed.inject(HttpTestingController);
		fixture = TestBed.createComponent(AiModels);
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

	function createChoice(model: string): AiModelChoice {
		return { provider: "anthropic", model };
	}

	function createAction(model: AiModelChoice | null): AiActionModel {
		return { actionKind: "refineShoppingListItem", model };
	}

	const createChange = (
		oldModel: AiModelChoice | null,
		newModel: AiModelChoice,
	): AiActionModelChange => ({
		actionKind: "refineShoppingListItem",
		oldModel,
		newModel,
		changedAt: new Date(2026, 1, 3, 4, 5).getTime(),
		changedBy: "Erika Beispiel",
	});

	const expectList = () => backend.expectOne({ method: "GET", url: modelsUrl });

	const show = (models: AiActionModel[], changes: AiActionModelChange[] = []) =>
		answer(expectList(), {
			appliesWithinSeconds: 120,
			models,
			changes,
		} satisfies AiModelList);

	const expectChange = ({ actionKind }: AiActionModel = refining) =>
		backend.expectOne({ method: "PUT", url: `${modelsUrl}/${actionKind}` });

	const findInputs = () =>
		Array.from(page.querySelectorAll<HTMLInputElement>("form input"));

	async function enter(...values: string[]): Promise<void> {
		findInputs().forEach((input, index) => {
			fill(input, values[index]);
		});
		await settle();
	}

	const readEntries = () => findInputs().map((input) => input.value);

	const readModels = () =>
		Array.from(page.querySelectorAll("tr:has([scope=row])"), (row) =>
			readTexts("th, p", row),
		);

	async function submit(model = " example-model-new "): Promise<void> {
		await click(`Ändern: ${title}`);
		await enter(model);
		await click("Speichern");
	}

	/** Up to the request, whose answer is still open. */
	async function change(): Promise<TestRequest> {
		await submit();
		await click("Ändern");
		return expectChange();
	}

	it("shows the model of each action, also of one it does not know, and says when a change applies", async () => {
		await show([
			refining,
			{
				actionKind: "newAction",
				model: { provider: "other-provider", model: "example-model-other" },
			},
			{ actionKind: "emptyAction", model: null },
		]);

		expect(readModels()).toEqual([
			[title, "example-model", "Anthropic"],
			["newAction", "example-model-other", "other-provider"],
			["emptyAction", "Kein Modell eingetragen"],
		]);
		expect(page.textContent).toContain(
			"Eine Änderung gilt spätestens nach 2 Minuten überall.",
		);
	});

	it("offers a retry when the models cannot be loaded", async () => {
		await refuse(expectList(), 503);

		expect(readAlerts()).toEqual(["Die Modelle konnten nicht geladen werden."]);

		await click("Erneut versuchen");
		await show([refining]);

		expect(readModels()).toEqual([[title, "example-model", "Anthropic"]]);
	});

	it("shows the changes of an action only in its own history", async () => {
		await show(
			[refining, other],
			[
				{ ...createChange(foreign, former), changedBy: null },
				createChange(null, foreign),
			],
		);
		await click(`Verlauf: ${title}`);

		expect(readHistory()).toEqual([
			[
				"03.02.2026, 04:05 Uhr, Gelöschtes Konto",
				"example-model-foreign (Anthropic)",
				"example-model (Anthropic)",
			],
			[
				"03.02.2026, 04:05 Uhr, Erika Beispiel",
				"kein Modell",
				"example-model-foreign (Anthropic)",
			],
		]);

		await click(`Verlauf: ${title}`);
		await click("Verlauf: otherAction");

		expect(readTexts("app-change-history li")).toEqual([
			"Bisher keine Änderung.",
		]);
	});

	it("changes the model after the confirmation", async () => {
		await show([refining]);
		await click(`Verlauf: ${title}`);
		await submit();

		expect(readDialog()).toEqual([
			"Modell ändern?",
			title,
			"example-model (Anthropic)",
			"example-model-new (Anthropic)",
		]);

		await click("Ändern");
		const request = expectChange();

		expect(request.request.body).toEqual({
			model: wanted,
			expectedModel: former,
		});
		expect(readTexts("[role=status]")).toEqual([
			"Das Modell wird getestet und gespeichert.",
		]);

		await answer(request, refiningAnew);
		await show([refiningAnew], [createChange(former, wanted)]);

		expect(readTexts("[role=status]")).toEqual([saved]);
		expect(readModels()).toEqual([[title, "example-model-new", "Anthropic"]]);
		expect(readHistory()).toHaveLength(1);
		expect(page.querySelector("form")).toBeNull();
		expect(document.activeElement).toBe(findButton(`Ändern: ${title}`));

		await click(`Ändern: ${title}`);

		expect(readEntries()).toEqual(["example-model-new"]);
		expect(readTexts("[role=status]")).toEqual([]);
	});

	it("enters the first model of an action", async () => {
		await show([createAction(null)]);
		await click(`Ändern: ${title}`);

		expect(readEntries()).toEqual([""]);

		await enter("example-model-new");
		await click("Speichern");

		expect(readDialog()?.[2]).toBe("kein Modell");

		await click("Ändern");

		expect(expectChange().request.body).toEqual({
			model: wanted,
			expectedModel: null,
		});
	});

	it("sends nothing when the person cancels the confirmation", async () => {
		await show([refining]);
		await submit("example-model-new");
		await click("Abbrechen");

		expect(readDialog()).toBeNull();
		expect(readEntries()).toEqual(["example-model-new"]);
		expect(readTexts("[role=status]")).toEqual([]);
	});

	it.each([
		["", "Gib eine Kennung mit höchstens 200 Zeichen ein."],
		[" ", "Gib eine Kennung mit höchstens 200 Zeichen ein."],
		["m".repeat(201), "Gib eine Kennung mit höchstens 200 Zeichen ein."],
		["SK-ANT-beispiel", "Die Kennung darf keinen Schlüssel enthalten."],
	])("refuses the identifier %j", async (model, message) => {
		await show([refining]);
		await submit(model);

		expect(readAlerts()).toEqual([message]);
		expect(readDialog()).toBeNull();
		expect(document.activeElement).toBe(findInputs()[0]);
	});

	it("takes an identifier with 200 characters", async () => {
		const longest = "m".repeat(200);
		await show([refining]);
		await submit(longest);

		expect(readAlerts()).toEqual([]);
		expect(readDialog()?.at(-1)).toBe(`${longest} (Anthropic)`);

		await click("Abbrechen");
	});

	it("explains an entry as soon as it is invalid, but one that is empty from the start only once the person saves it", async () => {
		await show([createAction(null)]);
		await click(`Ändern: ${title}`);

		expect(readAlerts()).toEqual([]);

		await click("Speichern");

		expect(readAlerts()).toEqual([
			"Gib eine Kennung mit höchstens 200 Zeichen ein.",
		]);

		await enter("sk-ant-beispiel");

		expect(readAlerts()).toEqual([
			"Die Kennung darf keinen Schlüssel enthalten.",
		]);

		await enter("example-model-new");

		expect(readAlerts()).toEqual([]);
	});

	it.each([
		[
			400,
			"ai-model-not-accepted",
			"unknownModel",
			"Der Anbieter kennt dieses Modell nicht.",
		],
		[
			400,
			"ai-model-not-accepted",
			"forbidden",
			"Der Schlüssel darf dieses Modell nicht nutzen.",
		],
		[
			400,
			"ai-model-not-accepted",
			"requestRejected",
			"Der Anbieter hat den Testaufruf mit diesem Modell abgelehnt. Vielleicht kann es nicht, was diese Aktion braucht.",
		],
		[
			400,
			"ai-model-not-accepted",
			"outputTruncated",
			"Die Antwort des Modells war zu lang und wurde abgeschnitten.",
		],
		[
			400,
			"ai-model-not-accepted",
			"answerUnusable",
			"Die Antwort des Modells war nicht brauchbar.",
		],
		[
			400,
			"ai-model-not-accepted",
			"noUsableKey",
			"Es gibt keinen nutzbaren Schlüssel. Prüfe zuerst die Schlüssel der KI.",
		],
		[
			400,
			"ai-model-not-accepted",
			"reason-of-a-newer-version",
			"Der Anbieter hat den Testaufruf mit diesem Modell abgelehnt. Vielleicht kann es nicht, was diese Aktion braucht.",
		],
		[
			502,
			"ai-provider-unavailable",
			undefined,
			"Der Anbieter ist gerade nicht erreichbar, das Modell konnte nicht getestet werden.",
		],
	])(
		"names why the test failed (%i %s %s) and keeps the entry",
		async (status, type, reason, message) => {
			await show([refining]);
			await refuse(await change(), status, type, { reason });

			expect(readAlerts()).toEqual([
				`${message} Es wurde nichts gespeichert. Deine Eingabe ist noch da.`,
			]);
			expect(readModels()).toEqual([[title, "example-model", "Anthropic"]]);
			expect(readEntries()).toEqual([" example-model-new "]);
		},
	);

	it("keeps the entry when the server refuses it", async () => {
		await show([refining]);
		await refuse(await change(), 400, "invalid-request");

		expect(readAlerts()).toEqual([
			"Der Server hat die Eingabe abgelehnt. Es wurde nichts gespeichert. Deine Eingabe ist noch da, bitte prüfe sie.",
		]);
		expect(readEntries()).toEqual([" example-model-new "]);
	});

	it("reloads after a conflict, keeps the entry and sends it with the current model once the person decides again", async () => {
		await show([refining]);
		await refuse(await change(), 409, "ai-model-changed");
		await show([createAction(foreign)]);

		expect(readAlerts()).toEqual([conflicted]);
		expect(readModels()).toEqual([
			[title, "example-model-foreign", "Anthropic"],
		]);
		expect(readEntries()).toEqual([" example-model-new "]);

		await click("Speichern");

		expect(readAlerts()).toEqual([]);
		expect(readDialog()?.[2]).toBe("example-model-foreign (Anthropic)");

		await click("Ändern");

		expect(expectChange().request.body.expectedModel).toEqual(foreign);
	});

	it("says that nothing is saved when the models cannot be loaded after a conflict, and names the current one once they are", async () => {
		await show([refining]);
		await refuse(await change(), 409, "ai-model-changed");
		await refuse(expectList(), 503);

		expect(readAlerts()).toEqual([
			outdated,
			"Das Modell wurde inzwischen geändert, der aktuelle Stand konnte aber nicht geladen werden. Es wurde nichts gespeichert.",
		]);

		await click("Modelle neu laden");
		await show([createAction(foreign)]);

		expect(readAlerts()).toEqual([conflicted]);
	});

	it.each([
		["the new one", refiningAnew, saved],
		["still the former one", refining, failed],
		["that of somebody else", createAction(foreign), failed],
	])(
		"compares the model after a lost answer: %s",
		async (_, current, message) => {
			await show([refining, { ...other, model: wanted }]);
			await loseAnswer(await change());
			await show([current, { ...other, model: wanted }]);

			expect(readTexts("[role=alert], [role=status]")).toEqual([message]);
		},
	);

	it("says that the outcome is unclear when the models cannot be loaded after a failure, until they are", async () => {
		await show([refining]);
		await loseAnswer(await change());
		await loseAnswer(expectList());

		expect(readAlerts()).toEqual([outdated, unclear]);
		expect(readEntries()).toEqual([" example-model-new "]);

		await click("Modelle neu laden");
		await show([refiningAnew]);

		expect(readAlerts()).toEqual([]);
		expect(readModels()).toEqual([[title, "example-model-new", "Anthropic"]]);
		expect(readEntries()).toEqual([" example-model-new "]);
	});

	it("says that nothing changed only after comparing it with the database", async () => {
		await show([refining]);
		await submit(" example-model ");

		expect(readTexts("[role=status]")).toEqual([
			"Das aktuelle Modell wird geladen.",
		]);
		expect(readDialog()).toBeNull();

		await show([refining]);

		expect(readAlerts()).toEqual(["Dieses Modell ist schon eingetragen."]);

		await click("Speichern");
		await show([createAction(foreign)]);

		expect(readAlerts()).toEqual([conflicted]);
		expect(readEntries()).toEqual([" example-model "]);
	});

	it("says that it cannot compare the entry when the models cannot be loaded, until they are", async () => {
		await show([refining]);
		await submit("example-model");
		await refuse(expectList(), 503);

		expect(readAlerts()).toEqual([
			outdated,
			"Das aktuelle Modell konnte nicht geladen werden. Es wurde nichts gespeichert. Deine Eingabe ist noch da, bitte versuche es erneut.",
		]);

		await click("Modelle neu laden");
		await show([refining]);

		expect(readAlerts()).toEqual([]);
	});

	it("locks the entry while it is tested and saved", async () => {
		const readLocks = () => [
			page.querySelector("select")?.disabled,
			...findInputs().map((input) => input.readOnly),
		];
		await show([refining]);
		const request = await change();
		await click("Abbrechen");
		await click("Speichern");

		expect(readLocks()).toEqual([true, true]);
		expect(readDialog()).toBeNull();

		await refuse(request, 502, "ai-provider-unavailable");

		expect(readLocks()).toEqual([false, false]);
	});

	it("keeps the entry for one action when the change of another loads the models again", async () => {
		await show([refining, other]);
		await click("Ändern: otherAction");
		await enter("example-model-other");
		await click(`Ändern: ${title}`);
		await enter("example-model-new", "example-model-other");
		findButton("Speichern").click();
		await settle();
		await click("Ändern");
		await answer(expectChange(), refiningAnew);
		await show([refiningAnew, { ...other, model: foreign }]);

		expect(readEntries()).toEqual(["example-model-other"]);

		await click("Speichern");

		expect(readDialog()).toEqual([
			"Modell ändern?",
			"otherAction",
			"example-model-foreign (Anthropic)",
			"example-model-other (Anthropic)",
		]);

		await click("Ändern");

		expect(expectChange(other).request.body.expectedModel).toEqual(foreign);
	});

	it("brings the message of a failed change into view", async () => {
		await show([refining]);
		await refuse(await change(), 503);
		await show([refining]);

		expect(scrollIntoView.mock.contexts.map(readText)).toEqual([failed]);
	});

	it("leaves no message in the console when the person leaves the page while a model is saved", async () => {
		const warn = vi.spyOn(console, "warn");
		await show([refining]);
		const request = await change();
		fixture.destroy();
		await answer(request, refiningAnew);
		await show([refiningAnew]);

		expect(warn).not.toHaveBeenCalled();
	});

	it("says that it loads the models again, sends nothing twice and reports another failure", async () => {
		await show([refining]);
		await answer(await change(), refiningAnew);
		await refuse(expectList(), 503);

		expect(readAlerts()).toEqual([outdated]);

		const button = findButton("Modelle neu laden");
		button.focus();
		await click("Modelle neu laden");
		await click("Modelle neu laden");

		expect(readTexts("[role=status]")).toEqual([
			"Die Modelle werden neu geladen.",
			saved,
		]);
		expect(readAlerts()).toEqual([]);

		await refuse(expectList(), 503);

		expect(readAlerts()).toEqual([outdated]);
		expect(document.activeElement).toBe(button);

		await click("Modelle neu laden");
		await show([refiningAnew]);

		expect(readModels()).toEqual([[title, "example-model-new", "Anthropic"]]);
		expect(document.activeElement).toBe(page.querySelector("h1"));
	});
});
