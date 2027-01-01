import {
	Component,
	computed,
	type ElementRef,
	effect,
	Injector,
	inject,
	type OnInit,
	signal,
	untracked,
	viewChild,
} from "@angular/core";
import {
	disabled,
	FormField,
	FormRoot,
	form,
	readonly,
	validate,
} from "@angular/forms/signals";
import { Router } from "@angular/router";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { HlmLabelImports } from "@spartan-ng/helm/label";
import { ChangeHistory } from "../../shared/change-history/change-history";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { replaceLostFocus } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { NumberField } from "../../shared/number-field";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import {
	AccountCreditsStore,
	type CreditCorrectionOutcome,
} from "../account-credits-store";
import { AccountStore } from "../account-store";
import {
	describeAmount,
	describeSignedAmount,
	emptyDraft,
	maximumAmount,
	maximumReasonLength,
	readAmount,
	readDraft,
} from "../credit-correction-value";

@Component({
	host: { class: "mt-6 block", "(focusin)": "hasHadFocus = true" },
	imports: [
		ChangeHistory,
		ConfirmDialog,
		FormField,
		FormRoot,
		HlmButtonImports,
		HlmCardImports,
		HlmLabelImports,
		Message,
		NumberField,
		ProgressMessage,
	],
	providers: [AccountCreditsStore],
	selector: "app-account-credits",
	templateUrl: "./account-credits.html",
})
export class AccountCredits implements OnInit {
	protected readonly store = inject(AccountCreditsStore);
	protected readonly accountStore = inject(AccountStore);
	protected readonly describeAmount = describeAmount;
	protected readonly maximumAmount = maximumAmount;
	protected readonly maximumReasonLength = maximumReasonLength;
	protected readonly status = signal<
		"idle" | "checking" | "not-loaded" | "sending" | CreditCorrectionOutcome
	>("idle");
	protected readonly isBusy = computed(
		() => this.status() === "checking" || this.status() === "sending",
	);
	protected readonly isReloading = signal(false);
	protected readonly isRefused = signal(false);
	protected readonly history = computed(
		() =>
			this.store.corrections()?.map((correction) => ({
				action: describeSignedAmount(correction.amount),
				reason: correction.reason,
				changedAt: correction.bookedAt,
				changedBy: correction.authorDisplayName,
			})) ?? [],
	);
	private readonly draft = signal(emptyDraft);
	protected readonly isDeduction = computed(
		() => this.draft().direction === "deduction",
	);
	/** What the dialog shows and what is sent. */
	protected readonly correction = computed(() => {
		const entry = readDraft(this.draft());
		return entry && this.store.prepare(entry);
	});
	protected readonly correctionForm = form(
		this.draft,
		(path) => {
			// Browsers ignore readonly for radio buttons
			disabled(path.direction, { when: () => this.isBusy() });
			readonly(path.amount, { when: () => this.isBusy() });
			readonly(path.reason, { when: () => this.isBusy() });
			validate(path.direction, ({ value }) =>
				value() === "" ? { kind: "missing" } : undefined,
			);
			validate(path.amount, ({ value }) =>
				readAmount(value()) === null ? { kind: "not-allowed" } : undefined,
			);
			validate(path.reason, ({ value }) => {
				const { length } = value().trim();
				if (length === 0) {
					return { kind: "missing" };
				}
				return length > maximumReasonLength ? { kind: "too-long" } : undefined;
			});
		},
		{
			submission: {
				action: () => this.confirmAndSend(),
				onInvalid: () => {
					this.isRefused.set(true);
					this.correctionForm()
						.errorSummary()[0]
						.fieldTree()
						.focusBoundControl();
				},
			},
		},
	);
	protected hasHadFocus = false;
	private readonly injector = inject(Injector);
	private readonly heading =
		viewChild.required<ElementRef<HTMLElement>>("heading");
	private readonly confirmation =
		viewChild.required<ConfirmDialog>("confirmation");
	private readonly leaveConfirmation =
		viewChild.required<ConfirmDialog>("leaveConfirmation");
	private readonly router = inject(Router);
	private leaveAnswer: Promise<boolean> | null = null;

	constructor() {
		// Each of these replaces or disables what may have held the focus, the heading stays
		effect(() => {
			this.store.hasFailed();
			this.store.isLocked();
			this.isBusy();
			this.isReloading();
			untracked(() => {
				// A focus outside of this page is up to the page of the account
				if (this.hasHadFocus) {
					replaceLostFocus(this.injector, this.heading);
				}
			});
		});
		effect(() => {
			// A step forward to this page again ends the navigation that asked and starts none
			if (this.router.currentNavigation() === null) {
				this.leaveConfirmation().cancel();
			}
		});
	}

	ngOnInit(): void {
		this.load();
	}

	/** Asks the person while the outcome of a correction is open, it would be gone with this page. */
	async confirmLeave(): Promise<boolean> {
		if (this.status() !== "sending" && !this.store.hasUnanswered()) {
			return true;
		}
		// Each further step back is a navigation of its own, which waits for the same answer
		this.leaveAnswer ??= this.askToLeave();
		return this.leaveAnswer;
	}

	protected load(): void {
		void this.store.load();
	}

	protected async reload(): Promise<void> {
		if (!this.isReloading()) {
			this.isReloading.set(true);
			await this.store.load();
			this.isReloading.set(false);
		}
	}

	private async askToLeave(): Promise<boolean> {
		const isLeaving = await this.leaveConfirmation().confirm();
		this.leaveAnswer = null;
		if (!isLeaving) {
			// On a phone the link was in the sidebar, which has closed meanwhile
			replaceLostFocus(this.injector, this.heading);
		}
		return isLeaving;
	}

	private async confirmAndSend(): Promise<undefined> {
		this.status.set("checking");
		const obstacle = await this.store.check(this.correction);
		this.status.set(obstacle ?? "idle");
		const correction = this.correction();
		if (
			obstacle !== null ||
			correction === null ||
			this.accountStore.isMissing() ||
			this.store.isLocked()
		) {
			return;
		}
		if (await this.confirmation().confirm()) {
			this.status.set("sending");
			const outcome = await this.store.send(correction);
			this.status.set(outcome);
			if (outcome === "booked") {
				this.correctionForm().reset(emptyDraft);
				this.isRefused.set(false);
			}
		} else if (this.store.hasUnanswered()) {
			this.status.set("unanswered");
		}
	}
}
