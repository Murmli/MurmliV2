import {
	afterRenderEffect,
	Component,
	computed,
	type ElementRef,
	inject,
	input,
	signal,
	viewChild,
} from "@angular/core";
import { ChangeHistory } from "../shared/change-history";
import type { Setting } from "./setting";
import { SettingEditor } from "./setting-editor";
import { SettingStore } from "./setting-store";
import { findSettingText } from "./setting-text";
import { describeRange, describeText } from "./setting-value";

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
	private readonly editButton =
		viewChild<ElementRef<HTMLButtonElement>>("editButton");

	constructor() {
		let wasEditing = false;
		afterRenderEffect(() => {
			const isEditing = this.isEditing();
			// The focus was in the form that just disappeared
			if (
				wasEditing &&
				!isEditing &&
				document.activeElement === document.body
			) {
				this.editButton()?.nativeElement.focus();
			}
			wasEditing = isEditing;
		});
	}

	protected readonly describeStoredText = (text: string | null) =>
		text === null ? "kein Eintrag" : describeText(this.setting().kind, text);

	protected edit(): void {
		this.isSaved.set(false);
		this.isEditing.set(true);
	}

	protected finish(): void {
		this.isSaved.set(true);
		this.isEditing.set(false);
	}
}
