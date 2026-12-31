import { effect, inject } from "@angular/core";
import { signalStore, withHooks } from "@ngrx/signals";
import { CONFIGURATION } from "../configuration";
import { withPeriodReport } from "../shared/period-report";
import type { AccountAiUsage } from "./account";
import { isAccountMissing } from "./account-missing";
import { AccountStore } from "./account-store";

// Provided by the page, its state is the period in the address and the answers of the server
export const AccountAiUsageStore = signalStore(
	withPeriodReport<AccountAiUsage>(() => {
		const url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/accounts/ai-usage`;
		const accountId = inject(AccountStore).account()?.accountId;
		return (period) => ({
			url,
			method: "POST",
			body: { accountId, ...period },
		});
	}),
	withHooks({
		onInit({ _errors }, accountStore = inject(AccountStore)) {
			effect(() => {
				if (_errors().some(isAccountMissing)) {
					accountStore.markMissing();
				}
			});
		},
	}),
);
