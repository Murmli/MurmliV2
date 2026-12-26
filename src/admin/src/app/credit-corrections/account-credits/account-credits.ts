import {
	Component,
	computed,
	type ElementRef,
	effect,
	Injector,
	inject,
	input,
	type OnInit,
	output,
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
import { ChangeHistory } from "../../shared/change-history/change-history";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { replaceLostFocus } from "../../shared/lost-focus";
import type { CreditCorrection } from "../account";
import {
	AccountCreditsStore,
	type CreditCorrectionOperation,
	type CreditCorrectionOutcome,
} from "../account-credits-store";
import { AccountSummary } from "../account-summary/account-summary";
import {
	describeAmount,
	describeSignedAmount,
	emptyDraft,
	maximumAmount,
	maximumReasonLength,
	readAmount,
	readDraft,
} from "../credit-correction-value";

interface PreparedCorrection extends CreditCorrection {
	readonly balance: number;
	/** Only where the same correction was already sent without an answer. */
	readonly operationId?: string;
}

@Component({
	imports: [ChangeHistory, ConfirmDialog, AccountSummary, FormField, FormRoot],
	providers: [AccountCreditsStore],
	selector: "app-account-credits",
	templateUrl: "./account-credits.html",
})
export class AccountCredits implements OnInit {
	readonly accountId = input.required<string>();
	readonly closed = output();
	protected readonly store = inject(AccountCreditsStore);
	protected readonly describeAmount = describeAmount;
	protected readonly maximumAmount = maximumAmount;
	protected readonly maximumReasonLength = maximumReasonLength;
	protected readonly status = signal<
		"idle" | "checking" | "not-loaded" | "sending" | CreditCorrectionOutcome
	>("idle");
	protected readonly isBusy = computed(
		() => this.status() === "checking" || this.status() === "sending",
	);
	protected readonly isRefused = signal(false);
	protected readonly isHistoryOpen = signal(true);
	protected readonly history = computed(
		() =>
			this.store.credits()?.corrections.map((correction) => ({
				action: describeSignedAmount(correction.amount),
				reason: correction.reason,
				changedAt: correction.bookedAt,
				changedBy: correction.authorDisplayName,
			})) ?? [],
	);
	protected readonly isLocked = computed(
		() => this.store.credits()?.account.isRefundLocked ?? false,
	);
	private readonly draft = signal(emptyDraft);
	protected readonly isDeduction = computed(
		() => this.draft().direction === "deduction",
	);
	private readonly unanswered = signal<
		readonly (CreditCorrectionOperation & PreparedCorrection)[]
	>([]);
	/** What the dialog shows and what is sent. */
	protected readonly correction = computed<PreparedCorrection | null>(() => {
		const entry = readDraft(this.draft());
		const credits = this.store.credits();
		if (entry === null || credits === null) {
			return null;
		}
		// With its balance too: the current one may already contain this correction
		return (
			this.unanswered().find(
				({ amount, reason }) =>
					amount === entry.amount && reason === entry.reason,
			) ?? { ...entry, balance: credits.account.balance }
		);
	});
	private readonly isCovered = computed(() => {
		const correction = this.correction();
		return (
			correction !== null &&
			(correction.amount > 0 || correction.balance + correction.amount >= 0)
		);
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
					this.status.update((status) =>
						status === "booked" ? "idle" : status,
					);
					this.correctionForm()
						.errorSummary()[0]
						.fieldTree()
						.focusBoundControl();
				},
			},
		},
	);
	private readonly injector = inject(Injector);
	private readonly heading =
		viewChild.required<ElementRef<HTMLElement>>("heading");
	private readonly dialog = viewChild.required(ConfirmDialog);

	constructor() {
		// Each of these replaces or disables what may have held the focus, the heading stays
		effect(() => {
			this.store.isMissing();
			this.store.hasFailed();
			this.isLocked();
			this.isBusy();
			untracked(() => replaceLostFocus(this.injector, this.heading));
		});
	}

	ngOnInit(): void {
		this.load();
	}

	protected load(): void {
		void this.store.load(this.accountId());
	}

	protected close(): void {
		if (!this.isBusy()) {
			this.closed.emit();
		}
	}

	private async confirmAndSend(): Promise<undefined> {
		if (!(await this.checkBalance())) {
			return;
		}
		const correction = this.correction();
		if (correction === null) {
			return;
		}
		const operation = { operationId: crypto.randomUUID(), ...correction };
		if (await this.dialog().confirm()) {
			await this.send(operation);
		} else if (this.unanswered().length > 0) {
			this.status.set("unanswered");
		}
	}

	// The page can be older than the database. A repetition keeps the balance from before its first attempt
	private async checkBalance(): Promise<boolean> {
		if (this.correction()?.operationId === undefined) {
			this.status.set("checking");
			await this.store.load(this.accountId());
			if (this.store.hasFailed()) {
				this.status.set("not-loaded");
				return false;
			}
			if (!this.isCovered()) {
				this.status.set("insufficient");
				return false;
			}
		}
		this.status.set("idle");
		return !this.store.isMissing() && !this.isLocked();
	}

	private async send(
		operation: CreditCorrectionOperation & PreparedCorrection,
	): Promise<void> {
		this.status.set("sending");
		const outcome = await this.store.correct(this.accountId(), operation);
		this.unanswered.update((operations) => [
			...operations.filter(
				({ operationId }) => operationId !== operation.operationId,
			),
			...(outcome === "unanswered" ? [operation] : []),
		]);
		this.status.set(outcome);
		if (outcome === "booked") {
			this.correctionForm().reset(emptyDraft);
			this.isRefused.set(false);
			this.isHistoryOpen.set(true);
		}
		if (["booked", "locked", "missing", "unanswered"].includes(outcome)) {
			this.load();
		}
	}
}
