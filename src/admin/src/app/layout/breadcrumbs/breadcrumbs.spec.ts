import { TestBed } from "@angular/core/testing";
import { Router } from "@angular/router";
import { provideBackend } from "../../../testing/backend";
import { readTexts } from "../../../testing/page";
import { Breadcrumbs } from "./breadcrumbs";

describe("Breadcrumbs", () => {
	it.each([
		["the start page", "/", ["Übersicht"]],
		["a page", "/ki-preise?tag=1#oben", ["KI", "Preise"]],
		[
			"the page of an account without its id",
			"/user/3f1c0f5e-0000-4000-8000-000000000001/credits",
			["User", "Konto", "Credits"],
		],
		["an unknown address", "/irgendwas/tief", ["Seite nicht gefunden"]],
	])("shows where %s belongs", async (_, address, expected) => {
		TestBed.configureTestingModule({ providers: provideBackend() });
		await TestBed.inject(Router).navigateByUrl(address);
		const fixture = TestBed.createComponent(Breadcrumbs);
		await fixture.whenStable();

		expect(readTexts("li:not([aria-hidden])", fixture.nativeElement)).toEqual(
			expected,
		);
	});
});
