import { HttpClient } from "@angular/common/http";
import { DestroyRef, inject } from "@angular/core";
import {
	patchState,
	signalStore,
	withComputed,
	withHooks,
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
	CreditBooking,
	CreditCorrection,
} from "./account";
import { isAccountMissing } from "./account-missing";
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
	/** The newest first, older ones on demand. */
	readonly bookings: readonly CreditBooking[] | null;
	readonly nextCursor: string | null;
	readonly olderStatus: "idle" | "loading" | "failed";
	/** The credits could not be loaded, what is shown may be old. */
	readonly hasFailed: boolean;
	readonly _unanswered: readonly PreparedCorrection[];
}

// Provided by the page, so a late answer never reaches the next account
export const AccountCreditsStore = signalStore(
	withState<AccountCreditsState>({
		bookings: null,
		nextCursor: null,
		olderStatus: "idle",
		hasFailed: false,
		_unanswered: [],
	}),
	withComputed(({ _unanswered }, { account } = inject(AccountStore)) => ({
		isRefundLocked: () => account()?.isRefundLocked ?? false,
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

			const fetchBookings = (cursor: string | null) =>
				firstValueFrom(
					http.post<AccountCredits>(`${url}/credit-bookings`, {
						accountId: readAccountId(),
						cursor,
					}),
				);

			async function loadNewest(): Promise<void> {
				patchState(store, { hasFailed: false });
				try {
					const { account, bookings, nextCursor } = await fetchBookings(null);
					accountStore.change(account, destroyRef);
					patchState(store, { bookings, nextCursor, olderStatus: "idle" });
				} catch (error) {
					if (isAccountMissing(error)) {
						accountStore.markMissing();
					} else {
						patchState(store, { hasFailed: true });
					}
				}
			}

			async function appendOlder(): Promise<void> {
				const cursor = store.nextCursor();
				// The list may have been replaced by one without older ones since the click
				if (cursor === null) {
					return;
				}
				patchState(store, { olderStatus: "loading" });
				try {
					// Its account is left out: a newer balance would not fit the newest booking any more
					const older = await fetchBookings(cursor);
					patchState(store, ({ bookings }) => ({
						bookings: [...(bookings ?? []), ...older.bookings],
						nextCursor: older.nextCursor,
						olderStatus: "idle" as const,
					}));
				} catch (error) {
					if (isAccountMissing(error)) {
						accountStore.markMissing();
					} else {
						patchState(store, { olderStatus: "failed" });
					}
				}
			}

			// One queue for both, otherwise older bookings could follow a list that was replaced meanwhile
			const enqueue = sequential((operation: () => Promise<void>) =>
				operation(),
			);

			/** Never fails, the outcome is in the signals. */
			const load = () => enqueue(loadNewest);

			async function correct({
				operationId,
				amount,
				reason,
			}: Required<PreparedCorrection>): Promise<CreditCorrectionOutcome> {
				try {
					accountStore.change(
						await firstValueFrom(
							http.post<Account>(
								`${url}/credit-corrections`,
								{ accountId: readAccountId(), amount, reason },
								{ headers: { "Murmli-Operation-Id": operationId } },
							),
						),
						destroyRef,
					);
					return "booked";
				} catch (error) {
					return readFailure(error);
				}
			}

			function readFailure(error: unknown): CreditCorrectionOutcome {
				if (hasProblemType(error, "credit-balance-insufficient")) {
					accountStore.change({ balance: error.error.balance }, destroyRef);
					return "insufficient";
				}
				if (hasProblemType(error, "credit-balance-locked")) {
					accountStore.change({ isRefundLocked: true }, destroyRef);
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
				/** Never fails, the outcome is in the signals. */
				async loadOlder(): Promise<void> {
					if (store.olderStatus() !== "loading") {
						// Already while it waits in the queue
						patchState(store, { olderStatus: "loading" });
						await enqueue(appendOlder);
					}
				},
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
	withHooks({ onInit: ({ load }) => void load() }),
);
