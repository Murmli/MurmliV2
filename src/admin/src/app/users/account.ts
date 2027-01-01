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

/** Kind, cause and action kind can be ones that only a newer API knows. */
export interface CreditBooking {
	readonly kind: string;
	/** Only of an expiry. */
	readonly cause: string | null;
	/** Only of a debit or its reversal. */
	readonly actionKind: string | null;
	readonly amount: number;
	readonly bookedAt: number;
	/** By a member of the shared subscription, also once the account of that member is deleted. */
	readonly isOrderedByOther: boolean;
	/** Only of a correction, as its author. */
	readonly reason: string | null;
	readonly authorDisplayName: string | null;
}

/** As RevenueCat last reported it. Status and renewal can be ones that only a newer version of it knows. */
export interface Subscription {
	/** The id of the product at RevenueCat. */
	readonly productId: string | null;
	readonly status: string | null;
	readonly periodStartsAt: number;
	readonly periodEndsAt: number | null;
	/** Of the last payment that was confirmed, null together with its end. */
	readonly paidPeriodStartsAt: number | null;
	readonly paidPeriodEndsAt: number | null;
	readonly refundedPeriodStartsAt: number | null;
	/** Also for a while after the end of the period, until the renewal is known. */
	readonly isActive: boolean;
	readonly autoRenewalStatus: string | null;
	/** Whether RevenueCat still lists it for this account. Otherwise the rest is the last known state. */
	readonly isListed: boolean;
	readonly isSandbox: boolean;
	readonly fetchedAt: number;
}

/** The newest period first. */
export interface AccountSubscriptions {
	readonly account: Account;
	readonly subscriptions: readonly Subscription[];
}

export interface RefreshedAccountSubscriptions extends AccountSubscriptions {
	/** Since the last query of the API, not since this page was loaded. */
	readonly subscriptionChanged: boolean;
}

/** The newest booking first. */
export interface AccountCredits {
	readonly account: Account;
	readonly bookings: readonly CreditBooking[];
	/** Of the next older ones, null if there are none. */
	readonly nextCursor: string | null;
}
