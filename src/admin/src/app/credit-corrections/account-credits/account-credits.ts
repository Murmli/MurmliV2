import {
	Component,
	computed,
	type ElementRef,
	effect,
	Injector,
	inject,
	input,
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
import { Router, RouterLink } from "@angular/router";
import { NgIcon, provideIcons } from "@ng-icons/core";
import { lucideArrowLeft } from "@ng-icons/lucide";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { HlmLabelImports } from "@spartan-ng/helm/label";
import { ChangeHistory } from "../../shared/change-history/change-history";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { replaceLostFocus } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import {
	AccountCreditsStore,
	type CreditCorrectionOutcome,
} from "../account-credits-store";
import {
	describeAmount,
	describeDay,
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
		NgIcon,
		ProgressMessage,
		RouterLink,
	],
	providers: [AccountCreditsStore, provideIcons({ lucideArrowLeft })],
	selector: "app-account-credits",
	templateUrl: "./account-credits.html",
})
export class AccountCredits implements OnInit {
	readonly accountId = input.required<string>();
	protected readonly store = inject(AccountCreditsStore);
	protected readonly describeAmount = describeAmount;
	protected readonly describeDay = describeDay;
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
			this.store.credits()?.corrections.map((correction) => ({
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
	protected hasHadFocus = false;
	private readonly router = inject(Router);
	private readonly injector = inject(Injector);
	private readonly heading =
		viewChild.required<ElementRef<HTMLElement>>("heading");
	private readonly dialog = viewChild.required(ConfirmDialog);

	constructor() {
		// Each of these replaces or disables what may have held the focus, the heading stays
		effect(() => {
			this.store.isMissing();
			this.store.hasFailed();
			this.store.isLocked();
			this.isBusy();
			this.isReloading();
			untracked(() => {
				// On the first page of the app nothing can lose the focus before the person has moved it there
				if (
					this.hasHadFocus ||
					this.router.lastSuccessfulNavigation()?.previousNavigation
				) {
					replaceLostFocus(this.injector, this.heading);
				}
			});
		});
	}

	ngOnInit(): void {
		this.load();
	}

	protected load(): void {
		void this.store.load(this.accountId());
	}

	protected async reload(): Promise<void> {
		if (!this.isReloading()) {
			this.isReloading.set(true);
			await this.store.load(this.accountId());
			this.isReloading.set(false);
		}
	}

	private async confirmAndSend(): Promise<undefined> {
		this.status.set("checking");
		const obstacle = await this.store.check(this.accountId(), this.correction);
		this.status.set(obstacle ?? "idle");
		const correction = this.correction();
		if (
			obstacle !== null ||
			correction === null ||
			this.store.isMissing() ||
			this.store.isLocked()
		) {
			return;
		}
		if (await this.dialog().confirm()) {
			this.status.set("sending");
			const outcome = await this.store.send(this.accountId(), correction);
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
