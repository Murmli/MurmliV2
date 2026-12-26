import { HttpErrorResponse, httpResource } from "@angular/common/http";
import { computed, inject } from "@angular/core";
import { toSignal } from "@angular/core/rxjs-interop";
import { ActivatedRoute, Router } from "@angular/router";
import {
	signalStore,
	withComputed,
	withMethods,
	withProps,
} from "@ngrx/signals";
import { CONFIGURATION } from "../configuration";
import type { AiUsageReport } from "./ai-usage-report";
import { isPeriodAllowed, type Period } from "./period";

// Provided by the page, its state is the period in the address and the answers of the server
export const AiUsageStore = signalStore(
	withProps(() => ({ _route: inject(ActivatedRoute) })),
	withProps(({ _route }) => {
		const address = toSignal(_route.queryParamMap, { requireSync: true });
		return {
			_addressPeriod: computed<Period | null>(() => {
				const from = address().get("von");
				const to = address().get("bis");
				return from === null && to === null
					? null
					: { from: from ?? "", to: to ?? "" };
			}),
		};
	}),
	withProps(({ _addressPeriod }) => {
		const url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/ai/usage`;
		return {
			// Loaded for every address, only this answer tells which day is today in Germany
			_defaultReport: httpResource<AiUsageReport>(() => url),
			_addressReport: httpResource<AiUsageReport>(() => {
				const period = _addressPeriod();
				return period && isPeriodAllowed(period)
					? { url, params: { ...period } }
					: undefined;
			}),
		};
	}),
	withComputed(({ _defaultReport, _addressPeriod, _addressReport }) => {
		const report = computed(() =>
			_addressPeriod() ? _addressReport : _defaultReport,
		);
		const usage = computed(() => {
			const current = report();
			return current.hasValue() ? current.value() : null;
		});
		const isAddressRefused = computed(() => {
			const period = _addressPeriod();
			const error = _addressReport.error();
			return (
				period !== null &&
				(!isPeriodAllowed(period) ||
					(error instanceof HttpErrorResponse && error.status === 400))
			);
		});
		return {
			usage,
			isAddressRefused,
			period: () => _addressPeriod() ?? usage(),
			today: () =>
				_defaultReport.hasValue() ? _defaultReport.value().to : null,
			isTodayLoading: () => _defaultReport.isLoading(),
			/** Also while it is loaded again. */
			hasTodayFailed: () => _defaultReport.error() !== undefined,
			isLoading: () => report().isLoading(),
			hasFailed: () => report().error() !== undefined && !isAddressRefused(),
			/** The number of days on which each model had answers but no price. */
			missingPrices: () => {
				const dayCounts = new Map<string, number>();
				for (const { groups } of usage()?.days ?? []) {
					const unpriced = groups.filter(({ sum }) => !sum.isCostComplete);
					for (const model of new Set(unpriced.map(({ model }) => model))) {
						dayCounts.set(model, (dayCounts.get(model) ?? 0) + 1);
					}
				}
				return Array.from(dayCounts, ([model, dayCount]) => ({
					model,
					dayCount,
				}));
			},
		};
	}),
	withMethods(
		({ _route, _defaultReport, _addressReport }, router = inject(Router)) => ({
			async show({ from, to }: Period): Promise<void> {
				await router.navigate([], {
					relativeTo: _route,
					queryParams: { von: from, bis: to },
					scroll: "manual",
				});
			},
			retry(): void {
				for (const report of [_defaultReport, _addressReport]) {
					if (report.error()) {
						report.reload();
					}
				}
			},
		}),
	),
);
