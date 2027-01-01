import { DatePipe } from "@angular/common";
import {
	Component,
	computed,
	type ElementRef,
	inject,
	signal,
	viewChild,
} from "@angular/core";
import { FormRoot, form, readonly } from "@angular/forms/signals";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { ChangeHistory } from "../../shared/change-history/change-history";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { describeSeconds } from "../../shared/duration";
import { replaceLostFocusAfter } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { validateReason } from "../../shared/reason";
import { ReasonField } from "../../shared/reason-field/reason-field";
import type { ChangeFailure } from "../../shared/stored-change";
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
	protected readonly status = signal<
		"idle" | "saving" | "paused" | "started" | ChangeFailure
	>("idle");
	protected readonly isRefused = signal(false);
	protected readonly reason = signal("");
	protected readonly reasonForm = form(
		this.reason,
		(path) => {
			readonly(path, { when: () => this.status() === "saving" });
			validateReason(path);
		},
		{
			submission: {
				action: () => this.confirmAndSave(),
				onInvalid: () => {
					this.status.set("idle");
					this.isRefused.set(true);
					this.reasonForm().focusBoundControl();
				},
			},
		},
	);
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

	protected async refresh(): Promise<void> {
		// While an outcome is unknown, the state shown is the one from before the change
		const isPaused = !this.page()?.isPaused;
		await this.store.refresh();
		if (this.status() === "outcome-unknown" && !this.store.isOutdated()) {
			this.finish(
				isPaused,
				this.page()?.isPaused === isPaused ? "saved" : "failed",
			);
		}
	}

	private async confirmAndSave(): Promise<undefined> {
		this.status.set("idle");
		const isPaused = !this.page()?.isPaused;
		if (await this.confirmation()?.confirm()) {
			this.status.set("saving");
			this.finish(
				isPaused,
				await this.store.change(isPaused, this.reason().trim()),
			);
		}
	}

	private finish(isPaused: boolean, outcome: "saved" | ChangeFailure): void {
		if (outcome === "saved") {
			this.status.set(isPaused ? "paused" : "started");
			this.reasonForm().reset("");
			this.isRefused.set(false);
		} else {
			this.status.set(outcome);
		}
	}
}
