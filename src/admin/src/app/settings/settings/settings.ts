import { Component, computed, inject } from "@angular/core";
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
	imports: [SettingItem],
	providers: [SettingStore],
	selector: "app-settings",
	templateUrl: "./settings.html",
})
export class Settings {
	protected readonly list = inject(SettingStore).list;
	protected readonly page = computed(() => {
		if (!this.list.hasValue()) {
			return null;
		}
		const { appliesWithinSeconds, settings } = this.list.value();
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
		};
	});
}
