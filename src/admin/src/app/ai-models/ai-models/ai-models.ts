import {
	Component,
	computed,
	type ElementRef,
	inject,
	viewChild,
} from "@angular/core";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { HlmTableImports } from "@spartan-ng/helm/table";
import { describeSeconds } from "../../shared/duration";
import { replaceLostFocusAfter } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { AiModelItem } from "../ai-model-item/ai-model-item";
import { AiModelStore } from "../ai-model-store";

@Component({
	imports: [
		AiModelItem,
		HlmButtonImports,
		HlmCardImports,
		HlmTableImports,
		Message,
		ProgressMessage,
	],
	providers: [AiModelStore],
	selector: "app-ai-models",
	templateUrl: "./ai-models.html",
})
export class AiModels {
	protected readonly store = inject(AiModelStore);
	protected readonly page = computed(() => {
		if (!this.store.list.hasValue()) {
			return null;
		}
		const { appliesWithinSeconds, models, changes } = this.store.list.value();
		return {
			appliesWithin: describeSeconds(appliesWithinSeconds),
			items: models.map((action) => ({
				action,
				history: changes
					.filter(({ actionKind }) => actionKind === action.actionKind)
					.map(({ oldModel, newModel, changedAt, changedBy }) => ({
						oldValue: oldModel,
						newValue: newModel,
						changedAt,
						changedBy,
					})),
			})),
		};
	});
	private readonly heading =
		viewChild.required<ElementRef<HTMLElement>>("heading");

	constructor() {
		replaceLostFocusAfter(this.store.isOutdated, this.heading);
	}
}
