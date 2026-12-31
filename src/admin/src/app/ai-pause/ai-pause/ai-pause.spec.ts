import type {
	HttpTestingController,
	TestRequest,
} from "@angular/common/http/testing";
import { RouterTestingHarness } from "@angular/router/testing";
import { apiOrigin, signIn } from "../../../testing/backend";
import {
	answer,
	click,
	fill,
	findButton,
	loseAnswer,
	readAlerts,
	readDialog,
	readHistory,
	readTexts,
	refuse,
	settle,
} from "../../../testing/page";
import type { AiPauseChange, AiPauseDetails } from "../ai-pause-details";

describe("AiPause", () => {
	const pauseUrl = `${apiOrigin}/v1/admin/ai/pause`;
	const pausedChange: AiPauseChange = {
		isPaused: true,
		reason: "Unbrauchbare Ergebnisse",
		changedAt: new Date(2026, 1, 3, 4, 5).getTime(),
		changedBy: "Max Muster",
	};
	const startedChange: AiPauseChange = {
		isPaused: false,
		reason: "Behoben",
		changedAt: new Date(2026, 1, 4, 5, 6).getTime(),
		changedBy: null,
	};
	const neverPaused: AiPauseDetails = {
		isPaused: false,
		appliesWithinSeconds: 65,
		changes: [],
	};
	const paused: AiPauseDetails = {
		isPaused: true,
		appliesWithinSeconds: 65,
		changes: [pausedChange],
	};
	const startedAgain: AiPauseDetails = {
		isPaused: false,
		appliesWithinSeconds: 65,
		changes: [startedChange, pausedChange],
	};
	const isRunning = "Die KI läuft.";
	const isPausing = "Die KI pausiert für alle Konten.";
	const pauseLabel = "KI für alle pausieren";
	const startLabel = "KI wieder starten";
	const reload = "Stand neu laden";
	const wasPaused =
		"Die KI wurde pausiert. Das gilt spätestens nach 1 Minute und 5 Sekunden überall.";
	const wasStarted =
		"Die KI wurde gestartet. Das gilt spätestens nach 1 Minute und 5 Sekunden überall.";
	const failed =
		"Das Speichern ist fehlgeschlagen. Deine Begründung ist noch da, bitte versuche es erneut.";
	const conflict =
		"Der Stand hat sich inzwischen geändert. Hier steht der aktuelle, es wurde nichts gespeichert. Deine Begründung ist noch da, entscheide neu.";
	const unknown =
		"Es ist unklar, ob die Änderung gespeichert wurde. Lade den Stand neu, bevor du es noch einmal versuchst.";
	let backend: HttpTestingController;
	let page: HTMLElement;

	beforeEach(async () => {
		vi.useFakeTimers();
		backend = await signIn("3f1c0f5e-0000-4000-8000-0000000000ff");
	});

	afterEach(() => {
		vi.useRealTimers();
		backend.verify();
	});

	const expectLoad = () => backend.expectOne(pauseUrl);

	const expectChange = () => backend.expectOne(`${pauseUrl}-changes`);

	/** Until the answer with the state. */
	async function open(): Promise<void> {
		const harness = await RouterTestingHarness.create("/ki-pause");
		page = harness.fixture.nativeElement;
		await settle();
	}

	async function show(details: AiPauseDetails): Promise<void> {
		await open();
		await answer(expectLoad(), details);
	}

	function findReason(): HTMLInputElement {
		const input = page.querySelector("input");
		if (!input) {
			throw new Error("There is no field for the reason");
		}
		return input;
	}

	async function enter(reason: string): Promise<void> {
		fill(findReason(), reason);
		await settle();
	}

	/** Until the answer to the change. */
	async function pause(): Promise<TestRequest> {
		await show(neverPaused);
		await enter(pausedChange.reason);
		await click(pauseLabel);
		await click("Pausieren");
		return expectChange();
	}

	/** Until the answer to the change. */
	async function start(): Promise<TestRequest> {
		await show(paused);
		await enter(startedChange.reason);
		await click(startLabel);
		await click("Starten");
		return expectChange();
	}

	const readStand = () => readTexts("section div > div > p", page);

	const readState = () => readStand()[0];

	const readButtons = () => readTexts("button", page);

	const readOutcomes = () => readTexts("[role=status]");

	it("shows a pause with who set it when, its history and how soon a change applies", async () => {
		await show(paused);

		expect(readStand()).toEqual([
			isPausing,
			"Seit 03.02.2026, 04:05 Uhr, veranlasst von Max Muster.",
		]);
		expect(readHistory()).toEqual([
			[
				"03.02.2026, 04:05 Uhr, Max Muster",
				"Pausiert",
				"Unbrauchbare Ergebnisse",
			],
		]);
		expect(page.textContent).toContain(
			"Eine Änderung gilt spätestens nach 1 Minute und 5 Sekunden überall.",
		);
	});

	it("shows since when the AI runs again, also after the account that started it is deleted", async () => {
		await show(startedAgain);

		expect(readStand()).toEqual([
			isRunning,
			"Seit 04.02.2026, 05:06 Uhr, veranlasst von einem gelöschten Konto.",
		]);
		expect(readHistory()[0]).toEqual([
			"04.02.2026, 05:06 Uhr, Gelöschtes Konto",
			"Gestartet",
			"Behoben",
		]);
	});

	it("names no time while the AI was never paused", async () => {
		await show(neverPaused);

		expect(readStand()).toEqual([isRunning]);
	});

	it("says who can see the reason", async () => {
		await show(neverPaused);

		expect(readTexts("app-reason-field p")).toEqual([
			"Sie steht nur hier im Admin-Bereich.",
		]);
	});

	it.each([
		{
			before: neverPaused,
			after: paused,
			label: pauseLabel,
			confirmLabel: "Pausieren",
			effect:
				"Das betrifft alle Konten. Laufende Aufträge gehen zu Ende, neue starten nicht. Einträge warten, bis die KI wieder gestartet ist. Erst danach werden sie bereinigt und dafür Credits abgebucht.",
			state: isPausing,
			outcome: wasPaused,
			next: startLabel,
		},
		{
			before: paused,
			after: startedAgain,
			label: startLabel,
			confirmLabel: "Starten",
			effect:
				"Das betrifft alle Konten. Wartende Einträge werden der Reihe nach bereinigt und dafür Credits abgebucht.",
			state: isRunning,
			outcome: wasStarted,
			next: pauseLabel,
		},
	])(
		"asks before it saves, then shows the new state and history: $label",
		async ({
			before,
			after,
			label,
			confirmLabel,
			effect,
			state,
			outcome,
			next,
		}) => {
			const { reason } = after.changes[0];
			await show(before);
			await enter(` ${reason} `);
			await click(label);

			expect(readDialog()).toEqual([`${label}?`, effect, reason]);

			await click("Abbrechen");

			expect(findReason().value).toBe(` ${reason} `);

			await click(label);
			await click(confirmLabel);
			const call = expectChange();

			expect(call.request.body).toEqual({ isPaused: after.isPaused, reason });

			await answer(call, after);
			await answer(expectLoad(), after);

			expect(readState()).toBe(state);
			expect(readHistory()).toHaveLength(after.changes.length);
			expect(readOutcomes()).toEqual([outcome]);
			expect(readButtons()).toEqual([next]);
			expect(findReason().value).toBe("");
			expect(readAlerts()).toEqual([]);
		},
	);

	it.each([
		{ details: neverPaused, label: pauseLabel },
		{ details: paused, label: startLabel },
	])("needs a reason: $label", async ({ details, label }) => {
		await show(details);
		await click(label);

		expect(readDialog()).toBeNull();
		expect(readAlerts()).toEqual(["Gib eine Begründung ein."]);
		expect(document.activeElement).toBe(findReason());

		await enter("x".repeat(201));
		await click(label);

		expect(readDialog()).toBeNull();
		expect(readAlerts()).toEqual([
			"Die Begründung darf höchstens 200 Zeichen haben.",
		]);
	});

	it("sends nothing twice", async () => {
		const call = await pause();
		await click(pauseLabel);

		expect(readDialog()).toBeNull();
		expect(findReason().readOnly).toBe(true);
		expect(readOutcomes()).toEqual(["Die Änderung wird gespeichert."]);

		await answer(call, paused);
		await answer(expectLoad(), paused);
	});

	it("overwrites no change made in the meantime, shows it, keeps the reason and lets the person decide anew", async () => {
		await refuse(await pause(), 409, "ai-pause-changed");
		await answer(expectLoad(), paused);

		expect(readAlerts()).toEqual([conflict]);
		expect(readState()).toBe(isPausing);
		expect(readHistory()).toHaveLength(1);
		expect(readButtons()).toEqual([startLabel]);
		expect(findReason().value).toBe(pausedChange.reason);
	});

	it.each([
		{
			stored: neverPaused,
			alerts: [failed],
			outcomes: [],
			reason: pausedChange.reason,
		},
		{ stored: paused, alerts: [], outcomes: [wasPaused], reason: "" },
	])(
		"finds out by loading whether a change without an answer was stored: $stored.isPaused",
		async ({ stored, alerts, outcomes, reason }) => {
			await loseAnswer(await pause());
			await answer(expectLoad(), stored);

			expect(readAlerts()).toEqual(alerts);
			expect(readOutcomes()).toEqual(outcomes);
			expect(findReason().value).toBe(reason);
		},
	);

	it.each([
		{
			outcome: "saved",
			finish: (call: TestRequest) => answer(call, paused),
			alert:
				"Der Stand konnte nicht neu geladen werden. Diese Seite zeigt vielleicht einen alten.",
			outcomes: [wasPaused],
			alertsOnceLoaded: [],
			reason: "",
		},
		{
			outcome: "refused",
			finish: (call: TestRequest) => refuse(call, 409, "ai-pause-changed"),
			alert:
				"Der Stand hat sich inzwischen geändert, der aktuelle konnte aber nicht geladen werden. Es wurde nichts gespeichert.",
			outcomes: [],
			alertsOnceLoaded: [conflict],
			reason: pausedChange.reason,
		},
	])(
		"offers only to load again until that succeeds after a change that was $outcome",
		async ({ finish, alert, outcomes, alertsOnceLoaded, reason }) => {
			await finish(await pause());
			await refuse(expectLoad(), 503);

			expect(readAlerts()).toEqual([alert]);
			expect(readOutcomes()).toEqual(outcomes);
			expect(readButtons()).toEqual([reload]);
			expect(document.activeElement?.textContent).toBe("KI-Pause");

			findButton(reload).focus();
			await click(reload);
			await answer(expectLoad(), paused);

			expect(readAlerts()).toEqual(alertsOnceLoaded);
			expect(readOutcomes()).toEqual(outcomes);
			expect(readState()).toBe(isPausing);
			expect(readButtons()).toEqual([startLabel]);
			expect(findReason().value).toBe(reason);
			expect(document.activeElement?.textContent).toBe("KI-Pause");
		},
	);

	it.each([
		{
			change: "pause that was stored",
			send: pause,
			stored: paused,
			alerts: [],
			outcomes: [wasPaused],
			reason: "",
		},
		{
			change: "pause that was not stored",
			send: pause,
			stored: neverPaused,
			alerts: [failed],
			outcomes: [],
			reason: pausedChange.reason,
		},
		{
			change: "start that was stored",
			send: start,
			stored: startedAgain,
			alerts: [],
			outcomes: [wasStarted],
			reason: "",
		},
	])(
		"offers only to load again after an unknown outcome and then says how it ended: $change",
		async ({ send, stored, alerts, outcomes, reason }) => {
			await loseAnswer(await send());
			await refuse(expectLoad(), 503);

			expect(readAlerts()).toEqual([unknown]);
			expect(readButtons()).toEqual([reload]);

			await click(reload);
			await refuse(expectLoad(), 503);

			expect(readAlerts()).toEqual([unknown]);

			await click(reload);
			await answer(expectLoad(), stored);

			expect(readAlerts()).toEqual(alerts);
			expect(readOutcomes()).toEqual(outcomes);
			expect(findReason().value).toBe(reason);
		},
	);

	it("offers a retry when the state cannot be loaded", async () => {
		await open();
		await refuse(expectLoad(), 503);

		expect(readAlerts()).toEqual(["Der Stand konnte nicht geladen werden."]);

		findButton("Erneut versuchen").focus();
		await click("Erneut versuchen");
		await answer(expectLoad(), paused);

		expect(readAlerts()).toEqual([]);
		expect(readState()).toBe(isPausing);
		expect(document.activeElement?.textContent).toBe("KI-Pause");
	});
});
