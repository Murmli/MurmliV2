import {
	Component,
	computed,
	type ElementRef,
	Injector,
	inject,
	input,
	signal,
	viewChild,
} from "@angular/core";
import { NgIcon, provideIcons } from "@ng-icons/core";
import { lucideHistory, lucideTriangleAlert } from "@ng-icons/lucide";
import { HlmBadgeImports } from "@spartan-ng/helm/badge";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { ChangeHistory } from "../../shared/change-history/change-history";
import { replaceLostFocus } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { describeTitle, findSettingText } from "../../shared/setting-text";
import {
	describeStoredText,
	describeText,
} from "../../shared/setting-value-text";
import type { Setting } from "../setting";
import { SettingEditor } from "../setting-editor/setting-editor";
import { SettingStore } from "../setting-store";
import { describeRange } from "../setting-value";

@Component({
	host: {
		class: "border-t @max-3xl/page:block",
		"[class.bg-muted/50]": "isOpen()",
	},
	imports: [
		ChangeHistory,
		HlmBadgeImports,
		HlmButtonImports,
		Message,
		NgIcon,
		SettingEditor,
	],
	providers: [provideIcons({ lucideHistory, lucideTriangleAlert })],
	selector: "tbody[appSettingItem]",
	templateUrl: "./setting-item.html",
})
export class SettingItem {
	readonly setting = input.required<Setting>();
	readonly appliesWithin = input.required<string>();
	protected readonly store = inject(SettingStore);
	protected readonly text = computed(() =>
		findSettingText(this.setting().name),
	);
	protected readonly title = computed(() => describeTitle(this.text()));
	protected readonly value = computed(() =>
		describeText(this.setting().kind, this.setting().value),
	);
	protected readonly range = computed(() => describeRange(this.setting()));
	protected readonly isEditing = signal(false);
	protected readonly isSaved = signal(false);
	protected readonly isHistoryOpen = signal(false);
	protected readonly isOpen = computed(
		() => this.isEditing() || this.isHistoryOpen(),
	);
	private readonly injector = inject(Injector);
	private readonly editButton =
		viewChild<ElementRef<HTMLButtonElement>>("editButton");
	private readonly history = viewChild(ChangeHistory);

	protected readonly describeStoredText = (text: string | null) =>
		describeStoredText(this.setting().kind, text);

	protected edit(): void {
		this.isSaved.set(false);
		this.isEditing.set(true);
	}

	protected finish(isSaved: boolean): void {
		this.isSaved.set(isSaved);
		this.isEditing.set(false);
		replaceLostFocus(this.injector, this.editButton);
	}

	protected reloadHistory(): void {
		this.history()?.reload();
	}
}
