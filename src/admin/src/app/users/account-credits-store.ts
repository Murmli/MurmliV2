import { HttpClient } from "@angular/common/http";
import { DestroyRef, inject } from "@angular/core";
import {
	patchState,
	signalStore,
	withComputed,
	withMethods,
	withState,
} from "@ngrx/signals";
import { firstValueFrom } from "rxjs";
import { CONFIGURATION } from "../configuration";
import { hasProblemType } from "../shared/problem-type";
import { sequential } from "../shared/sequential";
import type {
	Account,
	AccountCredits,
	BookedCreditCorrection,
	CreditCorrection,
} from "./account";
import { AccountStore } from "./account-store";

interface PreparedCorrection extends CreditCorrection {
	/** From before the first attempt, the current one may already contain this correction. */
	readonly balance: number;
	/** The same id books only once, however often it is sent. Only where the same correction was already sent without an answer. */
	readonly operationId?: string;
}

export type CreditCorrectionOutcome =
	| "booked"
	| "insufficient"
	| "locked"
	| "missing"
	| "rejected"
	/** It may be booked or not. */
	| "unanswered";

interface AccountCreditsState {
	readonly corrections: readonly BookedCreditCorrection[] | null;
	/** The credits could not be loaded, what is shown may be old. */
	readonly hasFailed: boolean;
	readonly _unanswered: readonly PreparedCorrection[];
}

// Provided by the page, so a late answer never reaches the next account
export const AccountCreditsStore = signalStore(
	withState<AccountCreditsState>({
		corrections: null,
		hasFailed: false,
		_unanswered: [],
	}),
	withComputed(({ _unanswered }, { account } = inject(AccountStore)) => ({
		isLocked: () => account()?.isRefundLocked ?? false,
		hasUnanswered: () => _unanswered().length > 0,
	})),
	withMethods(
		(
			store,
			accountStore = inject(AccountStore),
			http = inject(HttpClient),
			url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/accounts`,
			destroyRef = inject(DestroyRef),
		) => {
			const readAccountId = () => accountStore.account()?.accountId;

			function changeAccount(changes: Partial<Account>): void {
				// The account outlives this page, and a page opened since may already show a newer state
				if (!destroyRef.destroyed) {
					accountStore.change(changes);
				}
			}

			/** Never fails, the outcome is in the signals. */
			const load = sequential(async () => {
				patchState(store, { hasFailed: false });
				try {
					const { account, corrections } = await firstValueFrom(
						http.post<AccountCredits>(`${url}/credits`, {
							accountId: readAccountId(),
						}),
					);
					changeAccount(account);
					patchState(store, { corrections });
				} catch (error) {
					if (isAccountMissing(error)) {
						accountStore.markMissing();
					} else {
						patchState(store, { hasFailed: true });
					}
				}
			});

			async function correct({
				operationId,
				amount,
				reason,
			}: Required<PreparedCorrection>): Promise<CreditCorrectionOutcome> {
				try {
					changeAccount(
						await firstValueFrom(
							http.post<Account>(
								`${url}/credit-corrections`,
								{ accountId: readAccountId(), amount, reason },
								{ headers: { "Murmli-Operation-Id": operationId } },
							),
						),
					);
					return "booked";
				} catch (error) {
					return readFailure(error);
				}
			}

			function readFailure(error: unknown): CreditCorrectionOutcome {
				if (hasProblemType(error, "credit-balance-insufficient")) {
					changeAccount({ balance: error.error.balance });
					return "insufficient";
				}
				if (hasProblemType(error, "credit-balance-locked")) {
					changeAccount({ isRefundLocked: true });
					return "locked";
				}
				if (isAccountMissing(error)) {
					accountStore.markMissing();
					return "missing";
				}
				// Any other answer, such as a 401 or 408, says nothing about an earlier attempt
				return hasProblemType(error, "invalid-request")
					? "rejected"
					: "unanswered";
			}

			return {
				load,
				/** Null while the account is not loaded. */
				prepare(entry: CreditCorrection): PreparedCorrection | null {
					const account = accountStore.account();
					return (
						account &&
						(store
							._unanswered()
							.find(
								({ amount, reason }) =>
									amount === entry.amount && reason === entry.reason,
							) ?? { ...entry, balance: account.balance })
					);
				},
				/** Null if neither the load nor the balance speaks against the correction, which may still change during the load. The page can be older than the database, but a repetition stays as it was. */
				async check(
					readCorrection: () => PreparedCorrection | null,
				): Promise<"not-loaded" | "insufficient" | null> {
					if (readCorrection()?.operationId !== undefined) {
						return null;
					}
					await load();
					if (store.hasFailed()) {
						return "not-loaded";
					}
					const correction = readCorrection();
					return correction === null ||
						(correction.amount < 0 &&
							correction.balance + correction.amount < 0)
						? "insufficient"
						: null;
				},
				async send(
					correction: PreparedCorrection,
				): Promise<CreditCorrectionOutcome> {
					const operation = {
						operationId: crypto.randomUUID(),
						...correction,
					};
					const outcome = await correct(operation);
					patchState(store, ({ _unanswered }) => ({
						_unanswered: [
							..._unanswered.filter(
								({ operationId }) => operationId !== operation.operationId,
							),
							...(outcome === "unanswered" ? [operation] : []),
						],
					}));
					if (
						outcome === "booked" ||
						outcome === "locked" ||
						outcome === "unanswered"
					) {
						void load();
					}
					return outcome;
				},
			};
		},
	),
);

function isAccountMissing(error: unknown): boolean {
	return (
		hasProblemType(error, "account-not-found") ||
		hasProblemType(error, "account-gone")
	);
}
