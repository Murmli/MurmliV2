import type {
	HttpTestingController,
	TestRequest,
} from "@angular/common/http/testing";
import type { ComponentFixture } from "@angular/core/testing";
import { RouterTestingHarness } from "@angular/router/testing";
import { apiOrigin, signIn } from "../../../testing/backend";
import {
	answer,
	click,
	fill,
	findButton,
	findInputs,
	loseAnswer,
	readAlerts,
	readDialog,
	readHistory,
	readTexts,
	refuse,
	settle,
} from "../../../testing/page";
import type {
	MinimumVersionChange,
	MinimumVersionList,
	PlatformMinimumVersion,
} from "../minimum-version";

describe("MinimumVersions", () => {
	const versionsUrl = `${apiOrigin}/v1/admin/app/minimum-versions`;
	const reason = "Alte Schnittstelle entfällt";
	const change = "Ändern: iOS";
	const remove = "Entfernen: iOS";
	const reload = "Stand neu laden";
	const isAvailable = "Ja, für alle verfügbar";
	const locksOut =
		"Alle mit einer älteren Version können die App bis zum Update nicht mehr nutzen.";
	const unreadable =
		"Gib drei Zahlen ohne führende Nullen und mit Punkten dazwischen ein, etwa 1.4.0.";
	const saved =
		"Gespeichert. Die Änderung gilt spätestens nach 1 Minute überall.";
	const failed =
		"Das Speichern ist fehlgeschlagen. Deine Eingabe ist noch da, bitte versuche es erneut.";
	const conflicted =
		"Die Mindestversion hat sich inzwischen geändert, jetzt gilt: 2.0.0. Es wurde nichts gespeichert. Deine Eingabe ist noch da, entscheide neu.";
	const unchanged = "Diese Mindestversion gilt schon.";
	const unknown =
		"Es ist unklar, ob die Änderung gespeichert wurde. Lade den Stand neu, bevor du es noch einmal versuchst.";
	const outdated =
		"Der Stand konnte nicht neu geladen werden. Diese Seite zeigt vielleicht einen alten.";
	const since = "Seit 03.02.2026, 04:05 Uhr, veranlasst von Max Muster.";
	let backend: HttpTestingController;
	let fixture: ComponentFixture<unknown>;
	let page: HTMLElement;

	beforeEach(async () => {
		vi.useFakeTimers();
		backend = await signIn();
	});

	afterEach(() => {
		vi.useRealTimers();
		vi.restoreAllMocks();
		backend.verify();
	});

	const createChange = (
		oldVersion: string | null,
		newVersion: string | null,
	): MinimumVersionChange => ({
		oldVersion,
		newVersion,
		reason,
		changedAt: new Date(2026, 1, 3, 4, 5).getTime(),
		changedBy: "Max Muster",
	});

	/** As if the version had replaced no minimum version. */
	const createMinimum = (
		platform: string,
		minimumVersion: string | null,
		changes = minimumVersion ? [createChange(null, minimumVersion)] : [],
	): PlatformMinimumVersion => ({ platform, minimumVersion, changes });

	const question = (version: string, store: string) =>
		`Ist Version ${version} oder eine neuere ${store} schon für alle verfügbar und nicht nur für einen Teil der Nutzer?`;

	const expectLoad = () =>
		backend.expectOne({ method: "GET", url: versionsUrl });

	const expectChange = (platform = "ios") =>
		backend.expectOne({ method: "PUT", url: `${versionsUrl}/${platform}` });

	const load = (...platforms: PlatformMinimumVersion[]) =>
		answer(expectLoad(), {
			appliesWithinSeconds: 60,
			platforms,
		} satisfies MinimumVersionList);

	/** Until the answer with the minimum versions. */
	async function open(): Promise<void> {
		const harness = await RouterTestingHarness.create("/mindestversion");
		fixture = harness.fixture;
		page = harness.fixture.nativeElement;
		await settle();
	}

	async function show(...platforms: PlatformMinimumVersion[]): Promise<void> {
		await open();
		await load(...platforms);
	}

	async function enter(...values: string[]): Promise<void> {
		findInputs().forEach((input, index) => {
			fill(input, values[index]);
		});
		await settle();
	}

	const readEntries = () => findInputs().map((input) => input.value);

	const readOutcomes = () => readTexts("[role=status]");

	const readCards = () =>
		Array.from(page.querySelectorAll("app-minimum-version-card"), (card) =>
			readTexts("h2, section div > div > p", card),
		);

	/** From 1.9.0 to 1.10.0, until the answer to the change. */
	async function raise(
		...others: PlatformMinimumVersion[]
	): Promise<TestRequest> {
		await show(...others, createMinimum("ios", "1.9.0"));
		await click(change);
		await enter("1.10.0", reason);
		await click("Speichern");
		await click(isAvailable);
		return expectChange();
	}

	/** While the editor of iOS stays open below, until the answer to the change. */
	async function removeFromAndroid(): Promise<TestRequest> {
		await click("Entfernen: Android");
		fill(findInputs()[0], "Anderer Grund");
		await settle();
		await click("Entfernen");
		await click("Entfernen");
		return expectChange("android");
	}

	it("shows each platform with since when and by whom, its history, how soon a change applies and when locked apps go on", async () => {
		await show(
			createMinimum("android", null, [
				{ ...createChange("1.4.0", null), changedBy: null },
				createChange(null, "1.4.0"),
			]),
			createMinimum("ios", "1.9.0"),
			createMinimum("new-platform", null),
		);

		expect(readCards()).toEqual([
			[
				"Android",
				"Keine Mindestversion, jede Version wird unterstützt.",
				"Seit 03.02.2026, 04:05 Uhr, veranlasst von einem gelöschten Konto.",
			],
			["iOS", "Mindestversion 1.9.0", since],
			["new-platform", "Keine Mindestversion, jede Version wird unterstützt."],
		]);
		expect(readHistory()).toEqual([
			[
				"03.02.2026, 04:05 Uhr, Gelöschtes Konto",
				reason,
				"1.4.0",
				"keine Mindestversion",
			],
			[
				"03.02.2026, 04:05 Uhr, Max Muster",
				reason,
				"keine Mindestversion",
				"1.4.0",
			],
			[
				"03.02.2026, 04:05 Uhr, Max Muster",
				reason,
				"keine Mindestversion",
				"1.9.0",
			],
			[],
		]);
		expect(page.textContent).toContain(
			"Eine Änderung gilt spätestens nach 1 Minute überall. Wird die Mindestversion gesenkt oder entfernt, geht es in gesperrten Apps weiter, sobald man sie das nächste Mal öffnet.",
		);
	});

	it.each([
		{
			name: "setting it on iOS",
			platform: "ios",
			before: null,
			open: "Festlegen: iOS",
			after: "1.4.0",
			warning: [locksOut, question("1.4.0", "im App Store")],
			confirm: isAvailable,
		},
		{
			name: "setting it on Android",
			platform: "android",
			before: null,
			open: "Festlegen: Android",
			after: "1.4.0",
			warning: [locksOut, question("1.4.0", "bei Google Play")],
			confirm: isAvailable,
		},
		{
			name: "raising it",
			platform: "ios",
			before: "1.9.0",
			open: change,
			after: "1.10.0",
			warning: [locksOut, question("1.10.0", "im App Store")],
			confirm: isAvailable,
		},
		{
			name: "lowering it",
			platform: "ios",
			before: "1.10.0",
			open: change,
			after: "1.9.0",
			warning: [],
			confirm: "Ändern",
		},
		{
			name: "removing it",
			platform: "ios",
			before: "1.9.0",
			open: remove,
			after: null,
			warning: [],
			confirm: "Entfernen",
		},
	])(
		"confirms $name, then shows the new state and history",
		async ({ platform, before, open, after, warning, confirm }) => {
			const entries = [...(after ? [` ${after} `] : []), ` ${reason} `];
			const submit = after ? "Speichern" : "Entfernen";
			await show(createMinimum(platform, before));
			await click(open);

			expect(document.activeElement).toBe(findInputs()[0]);

			await enter(...entries);
			await click(submit);

			expect(readDialog()).toEqual([
				after ? "Mindestversion ändern?" : "Mindestversion entfernen?",
				platform === "ios" ? "iOS" : "Android",
				before ?? "keine Mindestversion",
				after ?? "keine Mindestversion",
				reason,
				...warning,
			]);

			await click("Abbrechen");

			expect(readEntries()).toEqual(entries);

			await click(submit);
			await click(confirm);
			const call = expectChange(platform);

			expect(call.request.body).toEqual({
				minimumVersion: after,
				expectedMinimumVersion: before,
				reason,
			});
			expect(readOutcomes()).toEqual(["Die Änderung wird gespeichert."]);

			await answer(call, {});
			await load(createMinimum(platform, after, [createChange(before, after)]));

			expect(readOutcomes()).toEqual([saved]);
			expect(readCards()[0].slice(1)).toEqual([
				after
					? `Mindestversion ${after}`
					: "Keine Mindestversion, jede Version wird unterstützt.",
				since,
			]);
			expect(readHistory()).toEqual([
				[
					"03.02.2026, 04:05 Uhr, Max Muster",
					reason,
					before ?? "keine Mindestversion",
					after ?? "keine Mindestversion",
				],
			]);
			expect(findInputs()).toEqual([]);
			expect(document.activeElement?.textContent).toBe(
				after ? "Ändern" : "Festlegen",
			);
		},
	);

	it.each([
		{ before: "1.9.0", after: "1.9.1", confirm: isAvailable },
		{ before: "1.9.9", after: "2.0.0", confirm: isAvailable },
		{ before: "2.0.0", after: "1.99.99", confirm: "Ändern" },
		{ before: "2.1.0", after: "2.0.99", confirm: "Ändern" },
		{ before: "1.4", after: "0.0.1", confirm: isAvailable },
	])(
		"asks whether the store has the version only if it locks out more: $before to $after",
		async ({ before, after, confirm }) => {
			await show(createMinimum("ios", before));
			await click(change);
			await enter(after, reason);
			await click("Speichern");

			expect(readDialog()?.includes(question(after, "im App Store"))).toBe(
				confirm === isAvailable,
			);

			await click(confirm);
			expectChange();
		},
	);

	it.each([
		{ open: change, submit: "Speichern", confirm: isAvailable, after: "1.4.0" },
		{ open: remove, submit: "Entfernen", confirm: "Entfernen", after: null },
	])(
		"repairs a stored version that is unreadable: $open",
		async ({ open, submit, confirm, after }) => {
			await show(createMinimum("ios", "1.4"));
			await click(open);
			await enter(...(after ? [after] : []), reason);
			await click(submit);
			await click(confirm);

			expect(expectChange().request.body).toEqual({
				minimumVersion: after,
				expectedMinimumVersion: "1.4",
				reason,
			});
		},
	);

	it.each([
		{ open: change, submit: "Speichern", entries: ["1.10.0"] },
		{ open: remove, submit: "Entfernen", entries: [] },
	])("needs a reason: $open", async ({ open, submit, entries }) => {
		await show(createMinimum("ios", "1.9.0"));
		await click(open);
		await enter(...entries, " ");
		await click(submit);

		expect(readDialog()).toBeNull();
		expect(readAlerts()).toEqual(["Gib eine Begründung ein."]);
		expect(document.activeElement).toBe(findInputs().at(-1));
	});

	it.each([
		"1",
		"1.4",
		"1.4.0.1",
		"1.4.",
		"01.4.0",
		"1.4.0+3",
		"1.4.0-beta",
		"1.-4.0",
		"1.4.x",
		"1.4.2147483648",
		" ",
	])(
		"reports a version that is unreadable while the person enters it: %j",
		async (version) => {
			await show(createMinimum("ios", "1.9.0"));
			await click(change);
			await enter(version, reason);

			expect(readAlerts()).toEqual([unreadable]);

			await click("Speichern");

			expect(readDialog()).toBeNull();
			expect(document.activeElement).toBe(findInputs()[0]);
		},
	);

	it("reports a version that is missing from the start only once the person saves it", async () => {
		await show(createMinimum("ios", null));
		await click("Festlegen: iOS");

		expect(readAlerts()).toEqual([]);

		await click("Speichern");

		expect(readAlerts()).toEqual([unreadable, "Gib eine Begründung ein."]);

		await enter("0.0.2147483647", reason);

		expect(readAlerts()).toEqual([]);
	});

	it("says that the version is already set only after comparing it with the database", async () => {
		await show(createMinimum("ios", "1.9.0"));
		await click(change);
		await enter(" 1.9.0 ", reason);
		await click("Speichern");

		expect(readDialog()).toBeNull();
		expect(readOutcomes()).toEqual(["Der aktuelle Stand wird geladen."]);

		await load(createMinimum("ios", "1.9.0"));

		expect(readAlerts()).toEqual([unchanged]);

		await click("Speichern");
		await load(createMinimum("ios", "2.0.0"));

		expect(readAlerts()).toEqual([conflicted]);
		expect(readEntries()).toEqual([" 1.9.0 ", reason]);
	});

	it("no longer says that the version is already set once the person enters another one or another one applies", async () => {
		await show(
			createMinimum("android", "1.9.0"),
			createMinimum("ios", "1.9.0"),
		);
		await click(change);
		await enter("1.9.0", reason);
		await click("Speichern");
		await load(
			createMinimum("android", "1.9.0"),
			createMinimum("ios", "1.9.0"),
		);
		await enter("1.9.1", reason);

		expect(readAlerts()).toEqual([]);

		await enter("1.9.0", reason);

		expect(readAlerts()).toEqual([unchanged]);

		await answer(await removeFromAndroid(), {});
		await load(createMinimum("android", null), createMinimum("ios", "2.0.0"));

		expect(readAlerts()).toEqual([]);
	});

	it("says that it cannot compare the version when the state cannot be loaded, until it is", async () => {
		await show(createMinimum("ios", "1.9.0"));
		await click(change);
		await enter("1.9.0", reason);
		await click("Speichern");
		await refuse(expectLoad(), 503);

		expect(readAlerts()).toEqual([
			outdated,
			"Der aktuelle Stand konnte nicht geladen werden. Es wurde nichts gespeichert. Deine Eingabe ist noch da, bitte versuche es erneut.",
		]);

		await click(reload);
		await load(createMinimum("ios", "1.9.0"));

		expect(readAlerts()).toEqual([]);
	});

	it("overwrites no change made in the meantime, shows it, keeps the entry and lets the person decide anew", async () => {
		await refuse(await raise(), 409, "minimum-app-version-changed");
		await load(createMinimum("ios", "2.0.0"));

		expect(readAlerts()).toEqual([conflicted]);
		expect(readCards()).toEqual([["iOS", "Mindestversion 2.0.0", since]]);
		expect(readEntries()).toEqual(["1.10.0", reason]);

		await click("Speichern");

		expect(readAlerts()).toEqual([]);
		expect(readDialog()).toEqual([
			"Mindestversion ändern?",
			"iOS",
			"2.0.0",
			"1.10.0",
			reason,
		]);

		await click("Ändern");

		expect(expectChange().request.body.expectedMinimumVersion).toBe("2.0.0");
	});

	it("removes nothing when the minimum version is already gone", async () => {
		await show(createMinimum("ios", "1.9.0"));
		await click(remove);
		await enter(reason);
		await click("Entfernen");
		await click("Entfernen");
		await refuse(expectChange(), 409, "minimum-app-version-changed");
		await load(createMinimum("ios", null));

		expect(readAlerts()).toEqual([
			conflicted.replace("2.0.0", "keine Mindestversion"),
		]);

		await click("Entfernen");
		await load(createMinimum("ios", null));

		expect(readAlerts()).toEqual(["Es gibt schon keine Mindestversion mehr."]);
	});

	it("says that nothing is saved when the state cannot be loaded after a conflict, and names the current version once it is", async () => {
		await refuse(await raise(), 409, "minimum-app-version-changed");
		await refuse(expectLoad(), 503);

		expect(readAlerts()).toEqual([
			outdated,
			"Die Mindestversion hat sich inzwischen geändert, der aktuelle Stand konnte aber nicht geladen werden. Es wurde nichts gespeichert.",
		]);

		await click(reload);
		await load(createMinimum("ios", "2.0.0"));

		expect(readAlerts()).toEqual([conflicted]);
	});

	it.each([
		["the new one", "1.10.0", saved],
		["still the former one", "1.9.0", failed],
		["that of somebody else", "2.0.0", failed],
	])(
		"compares the version after a lost answer: %s",
		async (_, current, message) => {
			await loseAnswer(await raise());
			await load(
				createMinimum("android", "1.10.0"),
				createMinimum("ios", current),
			);

			expect(readTexts("[role=alert], [role=status]")).toEqual([message]);
		},
	);

	it("says that the outcome is unclear when the state cannot be loaded after a failure, until it is", async () => {
		await loseAnswer(await raise());
		await refuse(expectLoad(), 503);

		expect(readAlerts()).toEqual([outdated, unknown]);

		await click(reload);
		await load(createMinimum("ios", "1.10.0"));

		expect(readAlerts()).toEqual([]);
		expect(readCards()).toEqual([["iOS", "Mindestversion 1.10.0", since]]);

		await click("Speichern");
		await load(createMinimum("ios", "1.10.0"));

		expect(readAlerts()).toEqual([unchanged]);
	});

	it.each([
		{
			name: "an unknown outcome",
			end: loseAnswer,
			current: "1.10.0",
			messages: [],
		},
		{
			name: "a conflict",
			end: (call: TestRequest) =>
				refuse(call, 409, "minimum-app-version-changed"),
			current: "2.0.0",
			messages: [conflicted],
		},
	])(
		"keeps $name settled when the state cannot be loaded after the change of the other platform",
		async ({ end, current, messages }) => {
			await end(await raise(createMinimum("android", "1.9.0")));
			await refuse(expectLoad(), 503);
			await click(reload);
			await load(
				createMinimum("android", "1.9.0"),
				createMinimum("ios", current),
			);
			await answer(await removeFromAndroid(), {});
			await refuse(expectLoad(), 503);

			expect(readAlerts()).toEqual([outdated, ...messages]);
		},
	);

	it("keeps the entry when the server refuses it", async () => {
		await refuse(await raise(), 400, "invalid-request");

		expect(readAlerts()).toEqual([failed]);
		expect(readEntries()).toEqual(["1.10.0", reason]);
	});

	it("locks the entry while it is saved and sends nothing twice", async () => {
		const call = await raise();
		await click("Abbrechen");
		await click("Speichern");

		expect(readDialog()).toBeNull();
		expect(findInputs().map((input) => input.readOnly)).toEqual([true, true]);

		await refuse(call, 400, "invalid-request");

		expect(findInputs().map((input) => input.readOnly)).toEqual([false, false]);
	});

	it("keeps the entry for one platform when the change of the other loads the state again", async () => {
		await show(
			createMinimum("android", "1.9.0"),
			createMinimum("ios", "1.9.0"),
		);
		await click(change);
		await enter("1.8.0", reason);
		await answer(await removeFromAndroid(), {});
		await load(createMinimum("android", null), createMinimum("ios", "1.7.0"));

		expect(readOutcomes()).toEqual([saved]);
		expect(readEntries()).toEqual(["1.8.0", reason]);

		await click("Speichern");

		expect(readDialog()).toEqual([
			"Mindestversion ändern?",
			"iOS",
			"1.7.0",
			"1.8.0",
			reason,
			locksOut,
			question("1.8.0", "im App Store"),
		]);

		await click(isAvailable);

		expect(expectChange().request.body.expectedMinimumVersion).toBe("1.7.0");
	});

	it("leaves no message in the console when the person leaves the page while a change is saved", async () => {
		const warn = vi.spyOn(console, "warn");
		const call = await raise();
		fixture.destroy();
		await answer(call, {});
		await load(createMinimum("ios", "1.10.0"));

		expect(warn).not.toHaveBeenCalled();
	});

	it("offers to load again when that failed after a saved change", async () => {
		await answer(await raise(), {});
		await refuse(expectLoad(), 503);

		expect(readAlerts()).toEqual([outdated]);
		expect(readOutcomes()).toEqual([saved]);

		findButton(reload).focus();
		await click(reload);

		expect(readOutcomes()).toEqual(["Der Stand wird neu geladen.", saved]);

		await load(createMinimum("ios", "1.10.0"));

		expect(readAlerts()).toEqual([]);
		expect(readCards()).toEqual([["iOS", "Mindestversion 1.10.0", since]]);
		expect(document.activeElement?.textContent).toBe("Mindestversion");
	});

	it("offers a retry when the state cannot be loaded", async () => {
		await open();
		await refuse(expectLoad(), 503);

		expect(readAlerts()).toEqual(["Der Stand konnte nicht geladen werden."]);

		findButton("Erneut versuchen").focus();
		await click("Erneut versuchen");
		await load(createMinimum("ios", "1.9.0"));

		expect(readAlerts()).toEqual([]);
		expect(readCards()).toEqual([["iOS", "Mindestversion 1.9.0", since]]);
		expect(document.activeElement?.textContent).toBe("Mindestversion");
	});
});
