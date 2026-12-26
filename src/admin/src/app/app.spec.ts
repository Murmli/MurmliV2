import { HttpTestingController } from "@angular/common/http/testing";
import { TestBed } from "@angular/core/testing";
import { Router } from "@angular/router";
import {
	accountUrl,
	createAccessToken,
	provideBackend,
	signOutUrl,
	tokenUrl,
} from "../testing/backend";
import { App } from "./app";

describe("App", () => {
	let backend: HttpTestingController;
	let page: HTMLElement;

	beforeEach(async () => {
		vi.useFakeTimers();
		TestBed.configureTestingModule({ providers: provideBackend() });
		backend = TestBed.inject(HttpTestingController);
		await TestBed.inject(Router).navigateByUrl("/irgendwas/tief");
		page = TestBed.createComponent(App).nativeElement;
	});

	afterEach(() => {
		vi.useRealTimers();
	});

	// Longer than a frame, in which Angular renders
	const settle = () => vi.advanceTimersByTimeAsync(20);

	async function signIn(): Promise<void> {
		backend.expectOne(tokenUrl).flush({ token: createAccessToken() });
		await settle();
		backend.expectOne(accountUrl).flush({ id: "account-1" });
		await settle();
	}

	async function click(label: string): Promise<void> {
		Array.from(page.querySelectorAll("button"))
			.find((button) => button.textContent === label)
			?.click();
		await settle();
	}

	it("offers a retry instead of the sign-in during an outage", async () => {
		backend.expectOne(tokenUrl).error(new ProgressEvent("error"));
		await settle();

		expect(page.querySelector("[role=alert]")?.textContent).toContain(
			"nicht erreichbar",
		);
		expect(page.querySelector("app-sign-in")).toBeNull();

		await click("Erneut versuchen");
		await signIn();

		expect(page.querySelector("header")?.textContent).toContain("account-1");
	});

	it("shows the requested page only after the sign-in", async () => {
		backend
			.expectOne(tokenUrl)
			.flush(null, { status: 401, statusText: "Unauthorized" });
		await settle();

		expect(page.querySelector("app-sign-in")).not.toBeNull();
		expect(page.querySelector("router-outlet")).toBeNull();
		expect(document.title).toBe("Murmli Admin");
	});

	it("shows the requested page to a person who is signed in", async () => {
		await signIn();

		expect(page.querySelector("main h1")?.textContent).toBe(
			"Seite nicht gefunden",
		);
		expect(document.title).toBe("Seite nicht gefunden – Murmli Admin");
	});

	it("stays signed in and says so when the sign-out fails", async () => {
		await signIn();
		await click("Abmelden");
		backend
			.expectOne(signOutUrl)
			.flush(null, { status: 500, statusText: "Internal Server Error" });
		await settle();

		expect(page.querySelector("header")?.textContent).toContain("account-1");
		expect(page.querySelector("[role=alert]")?.textContent).toContain(
			"Das Abmelden ist fehlgeschlagen",
		);
	});
});
