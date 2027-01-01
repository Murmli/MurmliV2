import { DatePipe } from "@angular/common";
import {
	Component,
	computed,
	type ElementRef,
	inject,
	viewChild,
} from "@angular/core";
import { FormRoot } from "@angular/forms/signals";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { ChangeHistory } from "../../shared/change-history/change-history";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { describeSeconds } from "../../shared/duration";
import { replaceLostFocusAfter } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { ReasonField } from "../../shared/reason-field/reason-field";
import { createSwitchForm } from "../../shared/switch-form";
import { AiPauseStore } from "../ai-pause-store";
import { describePauseChange } from "../ai-pause-value";

@Component({
	imports: [
		ChangeHistory,
		ConfirmDialog,
		DatePipe,
		FormRoot,
		HlmButtonImports,
		HlmCardImports,
		Message,
		ProgressMessage,
		ReasonField,
	],
	providers: [AiPauseStore],
	selector: "app-ai-pause",
	templateUrl: "./ai-pause.html",
})
export class AiPause {
	protected readonly store = inject(AiPauseStore);
	protected readonly page = computed(() => {
		if (!this.store.list.hasValue()) {
			return null;
		}
		const { isPaused, appliesWithinSeconds, changes } = this.store.list.value();
		return {
			isPaused,
			appliesWithin: describeSeconds(appliesWithinSeconds),
			history: changes.map((change) => ({
				action: describePauseChange(change),
				reason: change.reason,
				changedAt: change.changedAt,
				changedBy: change.changedBy,
			})),
		};
	});
	protected readonly switchForm = createSwitchForm({
		isOn: () => this.page()?.isPaused,
		isOutdated: this.store.isOutdated,
		reload: () => this.store.refresh(),
		confirm: () => this.confirmation()?.confirm(),
		change: (isPaused, reason) => this.store.change(isPaused, reason),
	});
	private readonly heading =
		viewChild.required<ElementRef<HTMLElement>>("heading");
	private readonly confirmation = viewChild(ConfirmDialog);

	constructor() {
		replaceLostFocusAfter(
			() => this.store.list.error() !== undefined,
			this.heading,
		);
		// The form and the button for loading again replace each other
		replaceLostFocusAfter(
			() => this.confirmation() !== undefined,
			this.heading,
		);
		replaceLostFocusAfter(this.store.isOutdated, this.heading);
	}
}
