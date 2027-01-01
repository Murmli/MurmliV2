import type { HttpTestingController } from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
import { Router } from "@angular/router";
import { apiOrigin, signIn } from "../../../testing/backend";
import {
	answer,
	readAlerts,
	readText,
	refuse,
	settle,
} from "../../../testing/page";
import { AiPauseNotice } from "./ai-pause-notice";

describe("AiPauseNotice", () => {
	const isPausing = "Die KI pausiert für alle Konten. Zur KI-Pause";
	let backend: HttpTestingController;
	let notice: HTMLElement;

	beforeEach(async () => {
		vi.useFakeTimers();
		backend = await signIn("3f1c0f5e-0000-4000-8000-0000000000ff");
	});

	afterEach(() => {
		vi.useRealTimers();
		backend.verify();
	});

	async function visit(address: string): Promise<void> {
		await TestBed.inject(Router).navigateByUrl(address);
		await settle();
	}

	/** Until the answer with the state on a page that shows it. */
	async function open(address: string): Promise<void> {
		await visit(address);
		notice = TestBed.createComponent(AiPauseNotice).nativeElement;
		await settle();
	}

	const expectLoad = () => backend.expectOne(`${apiOrigin}/v1/admin/ai/pause`);

	it.each([
		"/",
		"/ki-verbrauch?von=2026-02-01&bis=2026-02-02",
		"/ki-preise",
		"/ki-modelle",
		"/ki-schluessel",
	])("says on %s only while the AI is paused", async (address) => {
		await open(address);
		await answer(expectLoad(), { isPaused: true });

		expect(readText(notice)).toBe(isPausing);
		expect(notice.querySelector("a")?.getAttribute("href")).toBe("/ki-pause");

		await visit("/ki-pause");
		await visit(address);
		await answer(expectLoad(), { isPaused: false });

		expect(readText(notice)).toBe("");
	});

	it.each(["/ki-pause", "/einstellungen", "/user", "/irgendwas"])(
		"says and asks nothing on %s",
		async (address) => {
			await open("/");
			await answer(expectLoad(), { isPaused: true });
			await visit(address);

			expect(readText(notice)).toBe("");
		},
	);

	it("stays in place while the next page loads the state again", async () => {
		await open("/");
		await answer(expectLoad(), { isPaused: true });
		await visit("/ki-preise");
		const load = expectLoad();

		expect(readText(notice)).toBe(isPausing);

		await answer(load, { isPaused: true });

		expect(readText(notice)).toBe(isPausing);
	});

	it("asks nothing when only the query of the page changes", async () => {
		await open("/ki-verbrauch");
		await answer(expectLoad(), { isPaused: true });
		await visit("/ki-verbrauch?von=2026-02-01&bis=2026-02-02");

		expect(readText(notice)).toBe(isPausing);
	});

	it("says that the state could not be loaded and tries again with the next page", async () => {
		await open("/ki-preise");
		await refuse(expectLoad(), 503);

		expect(readAlerts()).toEqual([
			"Ob die KI gerade pausiert, konnte nicht geprüft werden. Zur KI-Pause",
		]);

		await visit("/ki-modelle");
		await answer(expectLoad(), { isPaused: true });

		expect(readAlerts()).toEqual([]);
		expect(readText(notice)).toBe(isPausing);
	});
});
