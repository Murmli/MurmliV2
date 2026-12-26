import { HttpClient, httpResource } from "@angular/common/http";
import { inject, Service } from "@angular/core";
import { firstValueFrom } from "rxjs";
import { CONFIGURATION } from "../configuration";
import type { Setting, SettingList } from "./setting";

// Provided by the page, so every visit starts with the current values
@Service({ autoProvided: false })
export class SettingStore {
	private readonly http = inject(HttpClient);
	private readonly url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/settings`;

	readonly list = httpResource<SettingList>(() => this.url);

	changesUrl(name: string): string {
		return `${this.settingUrl(name)}/changes`;
	}

	/** Fails with 409 unless the database still holds the text of the given setting. */
	async change(setting: Setting, value: string): Promise<void> {
		this.replace(
			await firstValueFrom(
				this.http.put<Setting>(this.settingUrl(setting.name), {
					value,
					expectedValue: setting.storedValue,
				}),
			),
		);
	}

	/** Loads the whole list but takes only this setting, so nothing else on the page changes under the person. Fails when the list no longer has it. */
	async refresh(name: string): Promise<Setting> {
		const { settings } = await firstValueFrom(
			this.http.get<SettingList>(this.url),
		);
		const current = settings.find((setting) => setting.name === name);
		if (!current) {
			throw new Error(`The list has no setting ${name}`);
		}
		this.replace(current);
		return current;
	}

	private settingUrl(name: string): string {
		return `${this.url}/${encodeURIComponent(name)}`;
	}

	private replace(changed: Setting): void {
		this.list.update(
			(list) =>
				list && {
					...list,
					settings: list.settings.map((setting) =>
						setting.name === changed.name ? changed : setting,
					),
				},
		);
	}
}
