import { signalStore, withMethods } from "@ngrx/signals";
import type { AccountRole } from "./account";
import { withAccountProperty } from "./account-property";

// Provided by the page, so every visit starts with the current role
export const AccountRoleStore = signalStore(
	withAccountProperty<AccountRole>({
		readPath: "admin-role",
		changePath: "admin-role-changes",
		conflictTypes: ["admin-role-changed", "account-is-locked"],
	}),
	withMethods((store) => ({
		change: (isGranted: boolean) =>
			store._change(
				{ isGranted },
				({ hasAdminRole }) => hasAdminRole === isGranted,
			),
	})),
);
