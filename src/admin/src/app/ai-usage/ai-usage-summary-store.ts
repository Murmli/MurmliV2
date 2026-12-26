import { httpResource } from "@angular/common/http";
import { inject } from "@angular/core";
import { signalStore, withMethods, withProps } from "@ngrx/signals";
import { CONFIGURATION } from "../configuration";
import type { AiUsageReport } from "./ai-usage-report";

// Not AiUsageStore, which takes its period from the address
export const AiUsageSummaryStore = signalStore(
	withProps(() => {
		const url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/ai/usage`;
		const report = httpResource<AiUsageReport>(() => url);
		return { _report: report, report: report.asReadonly() };
	}),
	withMethods(({ _report }) => ({ reload: () => _report.reload() })),
);
