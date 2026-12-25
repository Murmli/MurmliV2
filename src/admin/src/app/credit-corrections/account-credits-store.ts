import { HttpClient, HttpErrorResponse } from "@angular/common/http";
import { inject, Service, signal } from "@angular/core";
import { firstValueFrom } from "rxjs";
import { CONFIGURATION } from "../configuration";
import { hasProblemType } from "../shared/problem-type";
import type { Account, AccountCredits, CreditCorrection } from "./account";

/** The same id books only once, however often it is sent. */
export interface CreditCorrectionOperation extends CreditCorrection {
	readonly operationId: string;
}

export type CreditCorrectionOutcome =
	| "booked"
	| "insufficient"
	| "locked"
	| "missing"
	| "rejected"
	/** It may be booked or not. */
	| "unanswered";

const accountGone = "tag:murmli.de,2026:account-gone";
const accountNotFound = "tag:murmli.de,2026:account-not-found";
const balanceInsufficient = "tag:murmli.de,2026:credit-balance-insufficient";
const balanceLocked = "tag:murmli.de,2026:credit-balance-locked";
const invalidRequest = "tag:murmli.de,2026:invalid-request";

// Provided for each chosen account, so a late answer never reaches the next one
@Service({ autoProvided: false })
export class AccountCreditsStore {
	private readonly http = inject(HttpClient);
	private readonly apiOrigin = inject(CONFIGURATION).apiOrigin;

	readonly credits = signal<AccountCredits | null>(null);
	/** Deleted, or its deletion has begun. */
	readonly isMissing = signal(false);
	/** The account could not be loaded, `credits` may be old. */
	readonly hasFailed = signal(false);
	private lastLoad = Promise.resolve();

	/** Never fails, the outcome is in the signals. */
	load(accountId: string): Promise<void> {
		// One after the other, a late answer would bring back an older state
		this.lastLoad = this.lastLoad.then(() => this.request(accountId));
		return this.lastLoad;
	}

	async correct(
		accountId: string,
		{ operationId, amount, reason }: CreditCorrectionOperation,
	): Promise<CreditCorrectionOutcome> {
		try {
			this.changeAccount(
				await firstValueFrom(
					this.http.post<Account>(
						`${this.apiOrigin}/v1/admin/accounts/credit-corrections`,
						{ accountId, amount, reason },
						{ headers: { "Murmli-Operation-Id": operationId } },
					),
				),
			);
			return "booked";
		} catch (error) {
			return this.readFailure(error);
		}
	}

	private async request(accountId: string): Promise<void> {
		this.hasFailed.set(false);
		try {
			this.credits.set(
				await firstValueFrom(
					this.http.post<AccountCredits>(
						`${this.apiOrigin}/v1/admin/accounts/credits`,
						{ accountId },
					),
				),
			);
			this.isMissing.set(false);
		} catch (error) {
			if (isAccountMissing(error)) {
				this.isMissing.set(true);
			} else {
				this.hasFailed.set(true);
			}
		}
	}

	private readFailure(error: unknown): CreditCorrectionOutcome {
		if (!(error instanceof HttpErrorResponse)) {
			return "unanswered";
		}
		if (hasProblemType(error, balanceInsufficient)) {
			this.changeAccount({ balance: error.error.balance });
			return "insufficient";
		}
		if (hasProblemType(error, balanceLocked)) {
			this.changeAccount({ isRefundLocked: true });
			return "locked";
		}
		if (isAccountMissing(error)) {
			this.isMissing.set(true);
			return "missing";
		}
		// Any other answer, such as a 401 or 408, says nothing about an earlier attempt
		return hasProblemType(error, invalidRequest) ? "rejected" : "unanswered";
	}

	private changeAccount(changes: Partial<Account>): void {
		this.credits.update(
			(credits) =>
				credits && { ...credits, account: { ...credits.account, ...changes } },
		);
	}
}

function isAccountMissing(error: unknown): boolean {
	return (
		hasProblemType(error, accountNotFound) || hasProblemType(error, accountGone)
	);
}
