import { TestBed } from "@angular/core/testing";
import { provideRouter } from "@angular/router";
import { RouterTestingHarness } from "@angular/router/testing";
import { routes } from "./app.routes";

describe("routes", () => {
	it("shows the not-found page for an unknown address", async () => {
		TestBed.configureTestingModule({ providers: [provideRouter(routes)] });

		const harness = await RouterTestingHarness.create("/irgendwas/tief");

		expect(harness.routeNativeElement?.querySelector("h1")?.textContent).toBe(
			"Seite nicht gefunden",
		);
	});
});
