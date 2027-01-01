import { HttpClient } from "@angular/common/http";
import { inject } from "@angular/core";
import { signalStore, withMethods } from "@ngrx/signals";
import type { AiModelChoice } from "../shared/ai-model-text";
import {
	type AiSettingsFailure,
	changeAiSettings,
} from "../shared/ai-settings-change";
import { withRefreshableList } from "../shared/refreshable-list";
import { type AiActionModel, type AiModelList, isSameModel } from "./ai-model";

/** Why the model did not pass the test. */
const refusals = [
	"unknownModel",
	"forbidden",
	"requestRejected",
	"outputTruncated",
	"answerUnusable",
	"noUsableKey",
] as const;

export type AiModelFailure =
	AiSettingsFailure<(typeof refusals)[number]> | "not-loaded" | "unchanged";

// Provided by the page, so every visit starts with the current models
export const AiModelStore = signalStore(
	withRefreshableList<AiModelList>("/v1/admin/ai/models"),
	withMethods((store, http = inject(HttpClient)) => {
		const holds = (actionKind: string, model: AiModelChoice | null) =>
			store.list.hasValue() &&
			store.list
				.value()
				.models.some(
					(action) =>
						action.actionKind === actionKind &&
						isSameModel(action.model, model),
				);

		return {
			checkUnchanged: ({ actionKind, model }: AiActionModel) =>
				store._checkUnchanged(() => holds(actionKind, model)),
			/** Stores the model once it has passed a test, and only if the database still holds the one of the given action. */
			change(
				{ actionKind, model: expectedModel }: AiActionModel,
				model: AiModelChoice,
			) {
				return changeAiSettings({
					request: http.put(`${store._url}/${encodeURIComponent(actionKind)}`, {
						model,
						expectedModel,
					}),
					refusalType: "ai-model-not-accepted",
					refusals,
					unknownRefusal: "requestRejected",
					conflictTypes: ["ai-model-changed"],
					refresh: store._refresh,
					isStored: () => holds(actionKind, model),
				});
			},
		};
	}),
);
