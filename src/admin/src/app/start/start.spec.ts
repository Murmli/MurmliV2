import { HttpTestingController } from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
import { RouterTestingHarness } from "@angular/router/testing";
import {
	apiOrigin,
	createAccessToken,
	provideBackend,
	tokenUrl,
} from "../../testing/backend";
import {
	answer,
	click,
	readAlerts,
	readTexts,
	refuse,
	settle,
} from "../../testing/page";

describe("Start", () => {
	const settingsUrl = `${apiOrigin}/v1/admin/settings`;
	const usageUrl = `${apiOrigin}/v1/admin/ai/usage`;
	let backend: HttpTestingController;

	beforeEach(() => {
		vi.useFakeTimers();
		TestBed.configureTestingModule({ providers: provideBackend() });
		backend = TestBed.inject(HttpTestingController);
	});

	afterEach(() => {
		vi.useRealTimers();
		backend.verify();
	});

	async function open(address: string): Promise<void> {
		await RouterTestingHarness.create(address);
		await settle();
		backend.expectOne(tokenUrl).flush({ token: createAccessToken() });
		await settle();
	}

	const readProgress = () => readTexts("[role=status]");

	it("asks for the usage without the period in its address", async () => {
		await open("/?von=2026-02-01&bis=2026-02-02");

		backend.expectOne(settingsUrl);
		backend.expectOne(usageUrl);
	});

	it("loads only the part again that failed and leaves the other one alone", async () => {
		await open("/");
		await refuse(backend.expectOne(settingsUrl), 503);

		expect(readAlerts()).toEqual([
			"Die Einstellungen konnten nicht geladen werden.",
		]);
		expect(readProgress()).toEqual(["Der Verbrauch wird geladen."]);

		await refuse(backend.expectOne(usageUrl), 503);
		await click("Einstellungen erneut laden");
		await answer(backend.expectOne(settingsUrl), {
			appliesWithinSeconds: 90,
			settings: [],
		});

		expect(readAlerts()).toEqual([
			"Der Verbrauch konnte nicht geladen werden.",
		]);

		await click("Verbrauch erneut laden");
		backend.expectOne(usageUrl);

		expect(readAlerts()).toEqual([]);
		expect(readProgress()).toEqual(["Der Verbrauch wird geladen."]);
	});
});
