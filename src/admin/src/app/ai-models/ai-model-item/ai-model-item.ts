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
import { lucideHistory } from "@ng-icons/lucide";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { describeAction } from "../../shared/ai-action-text";
import { type AiModelChoice, describeModel } from "../../shared/ai-model-text";
import { describeProvider } from "../../shared/ai-provider-text";
import {
	type Change,
	ChangeHistory,
} from "../../shared/change-history/change-history";
import { replaceLostFocus } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import type { AiActionModel } from "../ai-model";
import { AiModelEditor } from "../ai-model-editor/ai-model-editor";

@Component({
	host: {
		class:
			"border-t @max-3xl/page:block @max-3xl/page:first-of-type:border-t-0",
		"[class.bg-muted/50]": "isOpen()",
	},
	imports: [AiModelEditor, ChangeHistory, HlmButtonImports, Message, NgIcon],
	providers: [provideIcons({ lucideHistory })],
	selector: "tbody[appAiModelItem]",
	templateUrl: "./ai-model-item.html",
})
export class AiModelItem {
	readonly action = input.required<AiActionModel>();
	readonly history = input.required<readonly Change<AiModelChoice>[]>();
	readonly appliesWithin = input.required<string>();
	protected readonly describeModel = describeModel;
	protected readonly describeProvider = describeProvider;
	protected readonly title = computed(() =>
		describeAction(this.action().actionKind),
	);
	protected readonly isEditing = signal(false);
	protected readonly isSaved = signal(false);
	protected readonly isHistoryOpen = signal(false);
	protected readonly isOpen = computed(
		() => this.isEditing() || this.isHistoryOpen(),
	);
	private readonly injector = inject(Injector);
	private readonly editButton =
		viewChild<ElementRef<HTMLButtonElement>>("editButton");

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
