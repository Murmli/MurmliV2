import { HttpClient } from "@angular/common/http";
import { inject } from "@angular/core";
import { signalStore, withMethods } from "@ngrx/signals";
import type { Observable } from "rxjs";
import {
	type AiSettingsFailure,
	changeAiSettings,
} from "../shared/ai-settings-change";
import { withRefreshableList } from "../shared/refreshable-list";
import { type AiKey, type AiKeyList, moveKey } from "./ai-key";
import { type AiKeyDraft, readLastCharacters } from "./ai-key-value";

/** Why the provider did not accept a key in the test. */
const refusals = ["invalid", "forbidden", "exhausted", "other"] as const;

export type AiKeyFailure = AiSettingsFailure<(typeof refusals)[number]>;

// Provided by the page, so every visit starts with the current keys
export const AiKeyStore = signalStore(
	withRefreshableList<AiKeyList>("/v1/admin/ai/keys"),
	withMethods((store, http = inject(HttpClient)) => {
		const findKeys = (provider: string) =>
			store.list.hasValue()
				? store.list.value().keys.filter((key) => key.provider === provider)
				: [];

		const readIds = (keys: readonly AiKey[]) => keys.map(({ id }) => id);

		const change = (request: Observable<unknown>, isStored: () => boolean) =>
			changeAiSettings({
				request,
				refusalType: "ai-key-not-accepted",
				refusals,
				unknownRefusal: "other",
				conflictTypes: ["ai-keys-changed"],
				refresh: store._refresh,
				isStored,
			});

		// Each takes all keys of the provider as the person knows them, the server changes nothing if they are others by now
		return {
			findKeys,
			/** Adds the key at the end once the provider has accepted it in a test. */
			add({ provider, name, key }: AiKeyDraft, known: readonly AiKey[]) {
				const expectedKeyIds = readIds(known);
				const lastCharacters = readLastCharacters(key);
				return change(
					http.post(store._url, { provider, name, key, expectedKeyIds }),
					() =>
						findKeys(provider).some(
							(added) =>
								!expectedKeyIds.includes(added.id) &&
								added.name === name &&
								added.lastCharacters === lastCharacters,
						),
				);
			},
			move(known: readonly AiKey[], from: number, to: number) {
				const { id, provider } = known[from];
				const newIds = readIds(moveKey(known, from, to));
				return change(
					http.put(`${store._url}/${id}/position`, {
						position: to + 1,
						expectedKeyIds: readIds(known),
					}),
					() => readIds(findKeys(provider)).join() === newIds.join(),
				);
			},
			remove({ id, provider }: AiKey, known: readonly AiKey[]) {
				return change(
					http.delete(`${store._url}/${id}`, {
						body: { expectedKeyIds: readIds(known) },
					}),
					() => !readIds(findKeys(provider)).includes(id),
				);
			},
		};
	}),
);
