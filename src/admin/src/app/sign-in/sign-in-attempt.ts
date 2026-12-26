import { HttpClient } from "@angular/common/http";
import { inject } from "@angular/core";
import { patchState, signalStore, withMethods, withState } from "@ngrx/signals";
import { firstValueFrom } from "rxjs";
import { CONFIGURATION } from "../configuration";
import { Session } from "../session/session";

type SignInFailure = "failed" | "popup-blocked";

export const SignInAttempt = signalStore(
	{ providedIn: "root" },
	withState({ running: false, failure: null as SignInFailure | null }),
	withMethods(
		(
			store,
			http = inject(HttpClient),
			{ authOrigin } = inject(CONFIGURATION),
			session = inject(Session),
		) => ({
			reportFailure: (failure: SignInFailure) => patchState(store, { failure }),
			forgetFailure: () => patchState(store, { failure: null }),
			async start(path: string, body: object): Promise<void> {
				if (store.running() || session.state().status !== "signed-out") {
					return;
				}
				patchState(store, { running: true, failure: null });
				try {
					await firstValueFrom(
						http.post(`${authOrigin}${path}`, body, {
							credentials: "include",
						}),
					);
					await session.restore();
					// The browser did not keep the cookie
					if (session.state().status === "signed-out") {
						patchState(store, { failure: "failed" });
					}
				} catch {
					patchState(store, { failure: "failed" });
				} finally {
					patchState(store, { running: false });
				}
			},
		}),
	),
);
