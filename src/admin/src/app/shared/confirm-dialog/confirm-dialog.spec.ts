import { Dialog } from "@angular/cdk/dialog";
import { inputBinding } from "@angular/core";
import { TestBed } from "@angular/core/testing";
import { click, findDialog, settle } from "../../../testing/page";
import { ProgressMessage } from "../progress-message/progress-message";
import { ConfirmDialog } from "./confirm-dialog";

describe("ConfirmDialog", () => {
	beforeEach(() => {
		vi.useFakeTimers();
	});

	afterEach(() => {
		vi.useRealTimers();
	});

	it("opens while another dialog is open, but not twice", async () => {
		TestBed.inject(Dialog).open(ProgressMessage);
		const { componentInstance: confirmDialog } = TestBed.createComponent(
			ConfirmDialog,
			{
				bindings: [
					inputBinding("heading", () => "Preis löschen?"),
					inputBinding("confirmLabel", () => "Löschen"),
				],
			},
		);
		await settle();

		const answer = confirmDialog.confirm();
		await settle();

		expect(findDialog()?.querySelector("h2")?.textContent).toBe(
			"Preis löschen?",
		);
		expect(await confirmDialog.confirm()).toBe(false);

		await click("Löschen");

		expect(await answer).toBe(true);
		expect(findDialog()).toBeNull();
	});
});
