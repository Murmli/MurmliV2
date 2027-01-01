import { Component, computed, inject, input } from "@angular/core";
import { ActivatedRoute, RouterLink } from "@angular/router";
import { NgIcon, provideIcons } from "@ng-icons/core";
import { lucideChevronRight } from "@ng-icons/lucide";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { HlmTableImports } from "@spartan-ng/helm/table";
import { CopyText } from "../../shared/copy-text/copy-text";
import { describeSeconds } from "../../shared/duration";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { findSettingText, type SettingPage } from "../../shared/setting-text";
import type { Setting } from "../setting";
import { SettingItem } from "../setting-item/setting-item";
import { SettingStore } from "../setting-store";

interface SettingSection {
	readonly heading: string;
	readonly explanation?: string;
	readonly settings: Setting[];
}

@Component({
	imports: [
		CopyText,
		HlmButtonImports,
		HlmCardImports,
		HlmTableImports,
		Message,
		NgIcon,
		ProgressMessage,
		RouterLink,
		SettingItem,
	],
	providers: [SettingStore, provideIcons({ lucideChevronRight })],
	selector: "app-settings",
	templateUrl: "./settings.html",
})
export class Settings {
	/** From the data of the route. */
	readonly page = input.required<SettingPage>();
	protected readonly title = inject(ActivatedRoute).snapshot.title;
	protected readonly store = inject(SettingStore);
	protected readonly content = computed(() => {
		if (!this.store.list.hasValue()) {
			return null;
		}
		const { appliesWithinSeconds, settings } = this.store.list.value();
		const sections = new Map<string, SettingSection>();
		for (const setting of settings) {
			const { page, section, label, explanation } = findSettingText(
				setting.name,
			);
			if (page !== this.page()) {
				continue;
			}
			const heading = section ?? label;
			const known = sections.get(heading) ?? {
				heading,
				explanation: section === null ? explanation : undefined,
				settings: [],
			};
			known.settings.push(setting);
			sections.set(heading, known);
		}
		return {
			appliesWithin: describeSeconds(appliesWithinSeconds),
			sections: [...sections.values()],
			defaults: JSON.stringify(
				Object.fromEntries(settings.map(({ name, value }) => [name, value])),
			),
		};
	});
}
