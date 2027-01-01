import {
	Component,
	computed,
	type ElementRef,
	inject,
	viewChild,
} from "@angular/core";
import { RouterLink } from "@angular/router";
import { NgIcon, provideIcons } from "@ng-icons/core";
import { lucideArrowRight } from "@ng-icons/lucide";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCard, HlmCardImports } from "@spartan-ng/helm/card";
import { replaceLostFocusAfter } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { describeTitle, findSettingText } from "../../shared/setting-text";
import { SettingStore } from "../setting-store";

@Component({
	host: { class: "summary-card" },
	hostDirectives: [HlmCard],
	imports: [
		HlmButtonImports,
		HlmCardImports,
		Message,
		NgIcon,
		ProgressMessage,
		RouterLink,
	],
	providers: [SettingStore, provideIcons({ lucideArrowRight })],
	selector: "app-setting-summary",
	templateUrl: "./setting-summary.html",
})
export class SettingSummary {
	protected readonly store = inject(SettingStore);
	protected readonly summary = computed(() => {
		if (!this.store.list.hasValue()) {
			return null;
		}
		const { settings } = this.store.list.value();
		return {
			count: settings.length,
			invalid: settings
				.filter(({ isValid }) => !isValid)
				.map(({ name, storedValue }) => {
					const text = findSettingText(name);
					return {
						name,
						page: text.page,
						title: describeTitle(text),
						isMissing: storedValue === null,
					};
				}),
		};
	});
	private readonly link = viewChild.required<ElementRef<HTMLElement>>("link");

	constructor() {
		replaceLostFocusAfter(
			() => this.store.list.error() !== undefined,
			this.link,
		);
	}
}
