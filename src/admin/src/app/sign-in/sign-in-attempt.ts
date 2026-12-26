import { HttpClient } from "@angular/common/http";
import { inject, Service, signal } from "@angular/core";
import { firstValueFrom } from "rxjs";
import { CONFIGURATION } from "../configuration";
import { Session } from "../session/session";

@Service()
export class SignInAttempt {
	private readonly http = inject(HttpClient);
	private readonly configuration = inject(CONFIGURATION);
	private readonly session = inject(Session);
	private readonly isRunning = signal(false);

	readonly running = this.isRunning.asReadonly();
	readonly failure = signal<"failed" | "popup-blocked" | null>(null);

	async start(path: string, body: object): Promise<void> {
		if (this.running() || this.session.state().status !== "signed-out") {
			return;
		}
		this.isRunning.set(true);
		this.failure.set(null);
		try {
			await firstValueFrom(
				this.http.post(`${this.configuration.authOrigin}${path}`, body, {
					credentials: "include",
				}),
			);
			await this.session.restore();
			// The browser did not keep the cookie
			if (this.session.state().status === "signed-out") {
				this.failure.set("failed");
			}
		} catch {
			this.failure.set("failed");
		} finally {
			this.isRunning.set(false);
		}
	}
}
