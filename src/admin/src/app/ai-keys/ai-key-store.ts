import {
	HttpClient,
	HttpErrorResponse,
	httpResource,
} from "@angular/common/http";
import { inject } from "@angular/core";
import {
	patchState,
	signalStore,
	withMethods,
	withProps,
	withState,
} from "@ngrx/signals";
import { firstValueFrom, type Observable } from "rxjs";
import { CONFIGURATION } from "../configuration";
import { hasProblemType } from "../shared/problem-type";
import { sequential } from "../shared/sequential";
import { type AiKey, type AiKeyList, moveKey } from "./ai-key";
import { type AiKeyDraft, readLastCharacters } from "./ai-key-value";

/** Why the provider did not accept a key in the test. */
const refusals = ["invalid", "forbidden", "exhausted", "other"] as const;

export type AiKeyFailure =
	| (typeof refusals)[number]
	/** The provider gave no usable answer to the test. */
	| "unavailable"
	| "rejected"
	/** The list already holds the keys stored in the meantime. */
	| "conflict"
	| "conflict-not-loaded"
	| "failed"
	| "outcome-unknown";

// Provided by the page, so every visit starts with the current keys
export const AiKeyStore = signalStore(
	withState({
		/** The list could not be loaded again although it may have changed. */
		isOutdated: false,
	}),
	withProps(() => {
		const url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/ai/keys`;
		const list = httpResource<AiKeyList>(() => url);
		return { _url: url, _list: list, list: list.asReadonly() };
	}),
	withMethods((store, http = inject(HttpClient)) => {
		/** False if that failed, the previous list then stays. */
		const refresh = sequential(async () => {
			try {
				store._list.set(await firstValueFrom(http.get<AiKeyList>(store._url)));
				patchState(store, { isOutdated: false });
				return true;
			} catch {
				patchState(store, { isOutdated: true });
				return false;
			}
		});

		const findKeys = (provider: string) =>
			store.list.hasValue()
				? store.list.value().keys.filter((key) => key.provider === provider)
				: [];

		const readIds = (keys: readonly AiKey[]) => keys.map(({ id }) => id);

		async function change(
			request: Observable<unknown>,
			isStored: () => boolean,
		): Promise<"saved" | AiKeyFailure> {
			try {
				await firstValueFrom(request);
				await refresh();
				return "saved";
			} catch (error) {
				if (hasProblemType(error, "ai-key-not-accepted")) {
					return (
						refusals.find((refusal) => refusal === error.error.reason) ??
						"other"
					);
				}
				if (hasProblemType(error, "ai-provider-unavailable")) {
					return "unavailable";
				}
				if (error instanceof HttpErrorResponse && error.status === 400) {
					return "rejected";
				}
				const isLoaded = await refresh();
				if (hasProblemType(error, "ai-keys-changed")) {
					return isLoaded ? "conflict" : "conflict-not-loaded";
				}
				if (!isLoaded) {
					return "outcome-unknown";
				}
				// The server may have stored the change although its answer got lost
				return isStored() ? "saved" : "failed";
			}
		}

		// Each takes all keys of the provider as the person knows them, the server changes nothing if they are others by now
		return {
			reload: () => store._list.reload(),
			refresh,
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
