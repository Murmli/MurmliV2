import { inputBinding } from "@angular/core";
import { TestBed } from "@angular/core/testing";
import { provideBackend } from "../../testing/backend";
import { NoAccess } from "./no-access";

describe("NoAccess", () => {
	const writeText = vi.fn();

	beforeEach(() => {
		vi.stubGlobal("navigator", { clipboard: { writeText } });
		TestBed.configureTestingModule({ providers: provideBackend() });
	});

	afterEach(() => {
		vi.resetAllMocks();
		vi.unstubAllGlobals();
	});

	async function copy(): Promise<string | undefined> {
		const fixture = TestBed.createComponent(NoAccess, {
			bindings: [inputBinding("accountId", () => "account-1")],
		});
		await fixture.whenStable();
		const page: HTMLElement = fixture.nativeElement;
		page.querySelector("button")?.click();
		await fixture.whenStable();
		return page.querySelector("[role=status]")?.textContent?.trim();
	}

	it("copies the account id and confirms it", async () => {
		writeText.mockResolvedValue(undefined);

		expect(await copy()).toBe("Konto-ID kopiert.");
		expect(writeText).toHaveBeenCalledExactlyOnceWith("account-1");
	});

	it("asks to copy the account id by hand when the browser refuses", async () => {
		writeText.mockRejectedValue(new DOMException("", "NotAllowedError"));

		expect(await copy()).toContain("Das Kopieren ist fehlgeschlagen.");
	});
});
