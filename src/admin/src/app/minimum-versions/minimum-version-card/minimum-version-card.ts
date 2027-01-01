import { DatePipe } from "@angular/common";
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
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { ChangeHistory } from "../../shared/change-history/change-history";
import { replaceLostFocus } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import {
	describeMinimumVersion,
	describePlatform,
} from "../../shared/minimum-version-text";
import type { PlatformMinimumVersion } from "../minimum-version";
import { MinimumVersionEditor } from "../minimum-version-editor/minimum-version-editor";

@Component({
	imports: [
		ChangeHistory,
		DatePipe,
		HlmButtonImports,
		HlmCardImports,
		Message,
		MinimumVersionEditor,
	],
	selector: "app-minimum-version-card",
	templateUrl: "./minimum-version-card.html",
})
export class MinimumVersionCard {
	readonly minimum = input.required<PlatformMinimumVersion>();
	readonly appliesWithin = input.required<string>();
	protected readonly describeMinimumVersion = describeMinimumVersion;
	protected readonly platform = computed(() =>
		describePlatform(this.minimum().platform),
	);
	protected readonly history = computed(() =>
		this.minimum().changes.map(({ oldVersion, newVersion, ...change }) => ({
			...change,
			oldValue: oldVersion,
			newValue: newVersion,
		})),
	);
	protected readonly editing = signal<"change" | "removal" | null>(null);
	protected readonly isSaved = signal(false);
	private readonly injector = inject(Injector);
	private readonly changeButton =
		viewChild<ElementRef<HTMLButtonElement>>("changeButton");

	protected edit(editing: "change" | "removal"): void {
		this.isSaved.set(false);
		this.editing.set(editing);
	}

	protected finish(isSaved: boolean): void {
		this.isSaved.set(isSaved);
		this.editing.set(null);
		replaceLostFocus(this.injector, this.changeButton);
	}
}
