import { HttpClient } from "@angular/common/http";
import { inject } from "@angular/core";
import { signalStore, withMethods } from "@ngrx/signals";
import { withRefreshableList } from "../shared/refreshable-list";
import { type ChangeFailure, storeChange } from "../shared/stored-change";
import type {
	MinimumVersionList,
	PlatformMinimumVersion,
} from "./minimum-version";

export type MinimumVersionFailure = ChangeFailure | "not-loaded" | "unchanged";

// Provided by the page, so every visit starts with the current minimum versions
export const MinimumVersionStore = signalStore(
	withRefreshableList<MinimumVersionList>("/v1/admin/app/minimum-versions"),
	withMethods((store, http = inject(HttpClient)) => {
		const holds = (platform: string, minimumVersion: string | null) =>
			store.list.hasValue() &&
			store.list
				.value()
				.platforms.some(
					(entry) =>
						entry.platform === platform &&
						entry.minimumVersion === minimumVersion,
				);

		return {
			/** The page can be older than the database. */
			async checkUnchanged({
				platform,
				minimumVersion,
			}: PlatformMinimumVersion): Promise<MinimumVersionFailure> {
				if (!(await store._refresh())) {
					return "not-loaded";
				}
				return holds(platform, minimumVersion) ? "unchanged" : "conflict";
			},
			/** Only if the database still holds the minimum version that the person has seen. */
			change(
				{
					platform,
					minimumVersion: expectedMinimumVersion,
				}: PlatformMinimumVersion,
				minimumVersion: string | null,
				reason: string,
			) {
				return storeChange({
					request: http.put(`${store._url}/${encodeURIComponent(platform)}`, {
						minimumVersion,
						expectedMinimumVersion,
						reason,
					}),
					conflictTypes: ["minimum-app-version-changed"],
					refresh: store._refresh,
					isStored: () => holds(platform, minimumVersion),
				});
			},
		};
	}),
);
