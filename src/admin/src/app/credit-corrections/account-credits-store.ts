import { HttpClient, HttpErrorResponse } from "@angular/common/http";
import { inject } from "@angular/core";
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
import type { Account, AccountCredits, CreditCorrection } from "./account";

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
	readonly credits: AccountCredits | null;
	/** Deleted, or its deletion has begun. */
	readonly isMissing: boolean;
	/** The account could not be loaded, `credits` may be old. */
	readonly hasFailed: boolean;
	readonly _unanswered: readonly PreparedCorrection[];
}

const accountGone = "tag:murmli.de,2026:account-gone";
const accountNotFound = "tag:murmli.de,2026:account-not-found";
const balanceInsufficient = "tag:murmli.de,2026:credit-balance-insufficient";
const balanceLocked = "tag:murmli.de,2026:credit-balance-locked";
const invalidRequest = "tag:murmli.de,2026:invalid-request";

// Provided for each chosen account, so a late answer never reaches the next one
export const AccountCreditsStore = signalStore(
	withState<AccountCreditsState>({
		credits: null,
		isMissing: false,
		hasFailed: false,
		_unanswered: [],
	}),
	withComputed(({ credits, _unanswered }) => ({
		isLocked: () => credits()?.account.isRefundLocked ?? false,
		hasUnanswered: () => _unanswered().length > 0,
	})),
	withMethods(
		(
			store,
			http = inject(HttpClient),
			url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/accounts`,
		) => {
			/** Never fails, the outcome is in the signals. */
			const load = sequential(async (accountId: string) => {
				patchState(store, { hasFailed: false });
				try {
					const credits = await firstValueFrom(
						http.post<AccountCredits>(`${url}/credits`, { accountId }),
					);
					patchState(store, { credits, isMissing: false });
				} catch (error) {
					patchState(
						store,
						isAccountMissing(error) ? { isMissing: true } : { hasFailed: true },
					);
				}
			});

			async function correct(
				accountId: string,
				{ operationId, amount, reason }: Required<PreparedCorrection>,
			): Promise<CreditCorrectionOutcome> {
				try {
					const account = await firstValueFrom(
						http.post<Account>(
							`${url}/credit-corrections`,
							{ accountId, amount, reason },
							{ headers: { "Murmli-Operation-Id": operationId } },
						),
					);
					patchState(store, changeAccount(account));
					return "booked";
				} catch (error) {
					return readFailure(error);
				}
			}

			function readFailure(error: unknown): CreditCorrectionOutcome {
				if (!(error instanceof HttpErrorResponse)) {
					return "unanswered";
				}
				if (hasProblemType(error, balanceInsufficient)) {
					patchState(store, changeAccount({ balance: error.error.balance }));
					return "insufficient";
				}
				if (hasProblemType(error, balanceLocked)) {
					patchState(store, changeAccount({ isRefundLocked: true }));
					return "locked";
				}
				if (isAccountMissing(error)) {
					patchState(store, { isMissing: true });
					return "missing";
				}
				// Any other answer, such as a 401 or 408, says nothing about an earlier attempt
				return hasProblemType(error, invalidRequest)
					? "rejected"
					: "unanswered";
			}

			return {
				load,
				/** Null while the account is not loaded. */
				prepare(entry: CreditCorrection): PreparedCorrection | null {
					const credits = store.credits();
					return (
						credits &&
						(store
							._unanswered()
							.find(
								({ amount, reason }) =>
									amount === entry.amount && reason === entry.reason,
							) ?? { ...entry, balance: credits.account.balance })
					);
				},
				/** Null if neither the load nor the balance speaks against the correction, which may still change during the load. The page can be older than the database, but a repetition stays as it was. */
				async check(
					accountId: string,
					readCorrection: () => PreparedCorrection | null,
				): Promise<"not-loaded" | "insufficient" | null> {
					if (readCorrection()?.operationId !== undefined) {
						return null;
					}
					await load(accountId);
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
					accountId: string,
					correction: PreparedCorrection,
				): Promise<CreditCorrectionOutcome> {
					const operation = {
						operationId: crypto.randomUUID(),
						...correction,
					};
					const outcome = await correct(accountId, operation);
					patchState(store, ({ _unanswered }) => ({
						_unanswered: [
							..._unanswered.filter(
								({ operationId }) => operationId !== operation.operationId,
							),
							...(outcome === "unanswered" ? [operation] : []),
						],
					}));
					if (outcome !== "insufficient" && outcome !== "rejected") {
						void load(accountId);
					}
					return outcome;
				},
			};
		},
	),
);

function changeAccount(changes: Partial<Account>) {
	return ({
		credits,
	}: Pick<AccountCreditsState, "credits">): Pick<
		AccountCreditsState,
		"credits"
	> => ({
		credits: credits && {
			...credits,
			account: { ...credits.account, ...changes },
		},
	});
}

function isAccountMissing(error: unknown): boolean {
	return (
		hasProblemType(error, accountNotFound) || hasProblemType(error, accountGone)
	);
}
