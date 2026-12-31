import { inject } from "@angular/core";
import { signalStore, withComputed } from "@ngrx/signals";
import { CONFIGURATION } from "../configuration";
import { withPeriodReport } from "../shared/period-report";
import type { AiUsageReport } from "./ai-usage-report";
import { findMissingPrices } from "./missing-prices";

// Provided by the page, its state is the period in the address and the answers of the server
export const AiUsageStore = signalStore(
	withPeriodReport<AiUsageReport>(() => {
		const url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/ai/usage`;
		return (period) => ({ url, params: { ...period } });
	}),
	withComputed(({ report }) => ({
		missingPrices: () => findMissingPrices(report()?.days ?? []),
	})),
);
