import { Component, computed, inject } from "@angular/core";
import { CopyText } from "../../shared/copy-text/copy-text";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import type { Setting } from "../setting";
import { SettingItem } from "../setting-item/setting-item";
import { SettingStore } from "../setting-store";
import { findSettingText, type SettingText } from "../setting-text";
import { describeSeconds } from "../setting-value";

interface SettingGroup {
	readonly text: SettingText;
	readonly settings: Setting[];
}

@Component({
	imports: [CopyText, ProgressMessage, SettingItem],
	providers: [SettingStore],
	selector: "app-settings",
	templateUrl: "./settings.html",
})
export class Settings {
	protected readonly store = inject(SettingStore);
	protected readonly page = computed(() => {
		if (!this.store.list.hasValue()) {
			return null;
		}
		const { appliesWithinSeconds, settings } = this.store.list.value();
		const groups = new Map<string, SettingGroup>();
		for (const setting of settings) {
			const text = findSettingText(setting.name);
			const group = groups.get(text.group) ?? { text, settings: [] };
			group.settings.push(setting);
			groups.set(text.group, group);
		}
		return {
			appliesWithin: describeSeconds(appliesWithinSeconds),
			groups: [...groups.values()],
			defaults: JSON.stringify(
				Object.fromEntries(settings.map(({ name, value }) => [name, value])),
			),
		};
	});
}
