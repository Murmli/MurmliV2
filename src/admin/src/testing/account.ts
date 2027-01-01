import type { HttpTestingController } from "@angular/common/http/testing";
import { RouterTestingHarness } from "@angular/router/testing";
import type { Account, AccountCredits } from "../app/users/account";
import { apiOrigin } from "./backend";
import { answer, settle } from "./page";

export const accountsUrl = `${apiOrigin}/v1/admin/accounts`;

export const account: Account = {
	accountId: "3f1c0f5e-0000-4000-8000-000000000001",
	displayName: "Erika Beispiel",
	createdAt: Date.parse("2026-02-28T23:30:00Z"),
	balance: 100,
	isPaidByOther: false,
	isRefundLocked: false,
	isLocked: false,
};

/** Without a booking. */
export const credits: AccountCredits = {
	account,
	bookings: [],
	nextCursor: null,
};

/** A page below the one of the account, until the answers to its own requests. */
export async function openAccountPage(
	backend: HttpTestingController,
	path: string,
	changes: Partial<Account> = {},
): Promise<HTMLElement> {
	const shown = { ...account, ...changes };
	const harness = await RouterTestingHarness.create(
		`/user/${shown.accountId}/${path}`,
	);
	await settle();
	await answer(backend.expectOne(`${accountsUrl}/search`), {
		accounts: [shown],
		hasMore: false,
	});
	return harness.fixture.nativeElement;
}
