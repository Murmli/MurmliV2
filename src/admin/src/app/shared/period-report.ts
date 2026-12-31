import {
	HttpErrorResponse,
	type HttpResourceRequest,
	httpResource,
} from "@angular/common/http";
import { computed, inject } from "@angular/core";
import { toSignal } from "@angular/core/rxjs-interop";
import { ActivatedRoute, Router } from "@angular/router";
import {
	signalStoreFeature,
	withComputed,
	withMethods,
	withProps,
} from "@ngrx/signals";
import { isPeriodAllowed, type Period } from "./period";

/** For the report of a page on the period in its address. The given function runs once, where it can inject. A request without a period asks for the default one of the API. */
export function withPeriodReport<Report extends Period>(
	prepareRequest: () => (period: Period | null) => HttpResourceRequest,
) {
	return signalStoreFeature(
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
			const createRequest = prepareRequest();
			return {
				// Loaded for every address, only this answer tells which day is today in Germany
				_defaultReport: httpResource<Report>(() => createRequest(null)),
				_addressReport: httpResource<Report>(() => {
					const period = _addressPeriod();
					return period && isPeriodAllowed(period)
						? createRequest(period)
						: undefined;
				}),
			};
		}),
		withComputed(({ _defaultReport, _addressPeriod, _addressReport }) => {
			const current = computed(() =>
				_addressPeriod() ? _addressReport : _defaultReport,
			);
			const report = computed(() => {
				const resource = current();
				return resource.hasValue() ? resource.value() : null;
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
				report,
				isAddressRefused,
				period: (): Period | null => _addressPeriod() ?? report(),
				today: () =>
					_defaultReport.hasValue() ? _defaultReport.value().to : null,
				isTodayLoading: () => _defaultReport.isLoading(),
				/** Also while it is loaded again. */
				hasTodayFailed: () => _defaultReport.error() !== undefined,
				isLoading: () => current().isLoading(),
				hasFailed: () => current().error() !== undefined && !isAddressRefused(),
				_errors: () => [_defaultReport.error(), _addressReport.error()],
			};
		}),
		withMethods(
			(
				{ _route, _defaultReport, _addressReport },
				router = inject(Router),
			) => ({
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
}
