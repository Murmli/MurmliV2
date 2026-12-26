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
import { ChangeHistory } from "../../shared/change-history/change-history";
import { replaceLostFocus } from "../../shared/lost-focus";
import type { Setting } from "../setting";
import { SettingEditor } from "../setting-editor/setting-editor";
import { SettingStore } from "../setting-store";
import { findSettingText } from "../setting-text";
import { describeRange, describeText } from "../setting-value";

@Component({
	imports: [ChangeHistory, SettingEditor],
	selector: "app-setting-item",
	templateUrl: "./setting-item.html",
})
export class SettingItem {
	readonly setting = input.required<Setting>();
	readonly appliesWithin = input.required<string>();
	protected readonly store = inject(SettingStore);
	protected readonly text = computed(() =>
		findSettingText(this.setting().name),
	);
	protected readonly title = computed(() => {
		const { label, productId } = this.text();
		return productId ? `${label}, Produkt ${productId}` : label;
	});
	protected readonly value = computed(() =>
		describeText(this.setting().kind, this.setting().value),
	);
	protected readonly range = computed(() => describeRange(this.setting()));
	protected readonly isEditing = signal(false);
	protected readonly isSaved = signal(false);
	private readonly injector = inject(Injector);
	private readonly editButton =
		viewChild<ElementRef<HTMLButtonElement>>("editButton");

	protected readonly describeStoredText = (text: string | null) =>
		text === null ? "kein Eintrag" : describeText(this.setting().kind, text);

	protected edit(): void {
		this.isSaved.set(false);
		this.isEditing.set(true);
	}

	protected finish(isSaved: boolean): void {
		this.isSaved.set(isSaved);
		this.isEditing.set(false);
		replaceLostFocus(this.injector, this.editButton);
	}
}
