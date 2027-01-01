import { signalStore, withMethods } from "@ngrx/signals";
import type { AccountLockDetails } from "./account";
import { withAccountProperty } from "./account-property";

// Provided by the page, so every visit starts with the current lock
export const AccountAiLockStore = signalStore(
	withAccountProperty<AccountLockDetails>({
		readPath: "ai-lock",
		changePath: "ai-lock-changes",
		conflictTypes: ["ai-lock-changed"],
	}),
	withMethods((store) => ({
		change: (isLocked: boolean, reason: string) =>
			store._change(
				{ isLocked, reason },
				(details) => details.isLocked === isLocked,
			),
	})),
);
