import { HttpClient, httpResource } from "@angular/common/http";
import { inject } from "@angular/core";
import { signalStore, withMethods, withProps } from "@ngrx/signals";
import { firstValueFrom } from "rxjs";
import { CONFIGURATION } from "../configuration";
import { hasProblemType } from "../shared/problem-type";
import type { Setting, SettingList } from "./setting";

export type SettingOutcome =
	| "not-loaded"
	| "unchanged"
	| "saved"
	| "rejected"
	| "failed"
	| "outcome-unknown"
	/** The list already holds the value stored in the meantime. */
	| "conflict"
	| "conflict-not-loaded";

const settingChanged = "tag:murmli.de,2026:setting-changed";
const settingValueInvalid = "tag:murmli.de,2026:setting-value-invalid";

// Provided by the page, so every visit starts with the current values
export const SettingStore = signalStore(
	withProps(() => {
		const url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/settings`;
		const list = httpResource<SettingList>(() => url);
		return { _url: url, _list: list, list: list.asReadonly() };
	}),
	withMethods(({ _url, _list }, http = inject(HttpClient)) => {
		const settingUrl = (name: string) => `${_url}/${encodeURIComponent(name)}`;

		const replace = (changed: Setting) =>
			_list.update(
				(list) =>
					list && {
						...list,
						settings: list.settings.map((setting) =>
							setting.name === changed.name ? changed : setting,
						),
					},
			);

		/** Loads the whole list but takes only this setting, so nothing else on the page changes under the person. Fails when the list no longer has it. */
		async function refresh(name: string): Promise<Setting> {
			const { settings } = await firstValueFrom(http.get<SettingList>(_url));
			const current = settings.find((setting) => setting.name === name);
			if (!current) {
				throw new Error(`The list has no setting ${name}`);
			}
			replace(current);
			return current;
		}

		return {
			reload: () => _list.reload(),
			changesUrl: (name: string) => `${settingUrl(name)}/changes`,
			/** The page can be older than the database. */
			async checkUnchanged({
				name,
				storedValue,
			}: Setting): Promise<SettingOutcome> {
				try {
					const current = await refresh(name);
					return current.storedValue === storedValue ? "unchanged" : "conflict";
				} catch {
					return "not-loaded";
				}
			},
			/** Saves only if the database still holds the text of the given setting. */
			async change(setting: Setting, value: string): Promise<SettingOutcome> {
				try {
					replace(
						await firstValueFrom(
							http.put<Setting>(settingUrl(setting.name), {
								value,
								expectedValue: setting.storedValue,
							}),
						),
					);
					return "saved";
				} catch (error) {
					if (hasProblemType(error, settingValueInvalid)) {
						return "rejected";
					}
					const isConflict = hasProblemType(error, settingChanged);
					try {
						const { storedValue } = await refresh(setting.name);
						if (isConflict) {
							return "conflict";
						}
						// The server may have stored the value although its answer got lost
						return storedValue === value ? "saved" : "failed";
					} catch {
						return isConflict ? "conflict-not-loaded" : "outcome-unknown";
					}
				}
			},
		};
	}),
);
