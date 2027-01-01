import { signalStore, withMethods } from "@ngrx/signals";
import type { AccountLockDetails, WholeAccountLockDetails } from "./account";
import { type AccountProperty, withAccountProperty } from "./account-property";

function createLockStore<Details extends AccountLockDetails>(
	property: AccountProperty<Details>,
) {
	return signalStore(
		withAccountProperty(property),
		withMethods((store) => ({
			change: (isLocked: boolean, reason: string) =>
				store._change(
					{ isLocked, reason },
					(details) => details.isLocked === isLocked,
				),
		})),
	);
}

// Both provided by the page, so every visit starts with the current locks
export const AccountAiLockStore = createLockStore<AccountLockDetails>({
	path: "ai-lock",
	conflictTypes: ["ai-lock-changed"],
});

export const AccountLockStore = createLockStore<WholeAccountLockDetails>({
	path: "lock",
	conflictTypes: ["account-lock-changed", "account-has-admin-role"],
	readAccount: ({ isLocked }) => ({ isLocked }),
});
