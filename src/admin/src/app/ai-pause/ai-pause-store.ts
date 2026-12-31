import { HttpClient } from "@angular/common/http";
import { inject } from "@angular/core";
import { signalStore, withMethods } from "@ngrx/signals";
import { withRefreshableList } from "../shared/refreshable-list";
import { storeChange } from "../shared/stored-change";
import type { AiPauseDetails } from "./ai-pause-details";

// Provided by the page, so every visit starts with the current state
export const AiPauseStore = signalStore(
	withRefreshableList<AiPauseDetails>("/v1/admin/ai/pause"),
	withMethods((store, http = inject(HttpClient)) => ({
		change: (isPaused: boolean, reason: string) =>
			storeChange({
				request: http.post(`${store._url}-changes`, { isPaused, reason }),
				conflictTypes: ["ai-pause-changed"],
				refresh: store._refresh,
				isStored: () =>
					store.list.hasValue() && store.list.value().isPaused === isPaused,
			}),
	})),
);
