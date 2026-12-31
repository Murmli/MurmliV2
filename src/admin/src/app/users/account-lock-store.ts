import { signalStore, withMethods } from "@ngrx/signals";
import type { WholeAccountLockDetails } from "./account";
import { withAccountProperty } from "./account-property";

// Provided by the page, so every visit starts with the current lock
export const AccountLockStore = signalStore(
	withAccountProperty<WholeAccountLockDetails>({
		readPath: "lock",
		changePath: "lock-changes",
		conflictTypes: ["account-lock-changed", "account-has-admin-role"],
		readAccount: ({ isLocked }) => ({ isLocked }),
	}),
	withMethods((store) => ({
		change: (isLocked: boolean, reason: string) =>
			store._change(
				{ isLocked, reason },
				(details) => details.isLocked === isLocked,
			),
	})),
);
