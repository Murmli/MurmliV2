import type { Period } from "../shared/period";

/** The balance is always the one of the account itself, also while somebody else pays for it. */
export interface Account {
	readonly accountId: string;
	readonly displayName: string | null;
	readonly createdAt: number;
	readonly balance: number;
	readonly isPaidByOther: boolean;
	readonly isRefundLocked: boolean;
	/** The whole account, by hand. Independent of the lock after a refund. */
	readonly isLocked: boolean;
}

export interface AccountSearchResult {
	readonly accounts: readonly Account[];
	readonly hasMore: boolean;
}

export interface ListedAccounts {
	readonly accounts: readonly Pick<Account, "accountId" | "displayName">[];
}

export interface AdminRoleChange {
	readonly isGranted: boolean;
	readonly changedAt: number;
	readonly changedBy: string | null;
}

export interface AccountRole {
	readonly hasAdminRole: boolean;
	/** The newest first. */
	readonly changes: readonly AdminRoleChange[];
}

/** Of a lock that a person sets by hand, on the AI or on the whole account. */
export interface AccountLockChange {
	readonly isLocked: boolean;
	readonly reason: string;
	readonly changedAt: number;
	readonly changedBy: string | null;
}

export interface AccountLockDetails {
	readonly isLocked: boolean;
	/** The newest first. */
	readonly changes: readonly AccountLockChange[];
}

/** An account with the role cannot be locked. */
export interface WholeAccountLockDetails extends AccountLockDetails {
	readonly hasAdminRole: boolean;
}

/** Counts the orders to the AI that the account has triggered, whoever paid for them. */
export interface AccountAiUsage extends Period {
	readonly orders: number;
	/** Every day of the period, also those without orders. */
	readonly days: readonly { readonly day: string; readonly orders: number }[];
}

/** A negative amount is a deduction. */
export interface CreditCorrection {
	readonly amount: number;
	readonly reason: string;
}

export interface BookedCreditCorrection extends CreditCorrection {
	readonly bookedAt: number;
	readonly authorDisplayName: string | null;
}

/** The newest correction first. */
export interface AccountCredits {
	readonly account: Account;
	readonly corrections: readonly BookedCreditCorrection[];
}
