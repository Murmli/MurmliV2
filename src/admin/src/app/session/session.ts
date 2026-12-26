import { HttpClient, HttpErrorResponse } from "@angular/common/http";
import { inject, Service, signal } from "@angular/core";
import { firstValueFrom } from "rxjs";
import { CONFIGURATION } from "../configuration";

export type SessionState =
	| { readonly status: "restoring" | "unavailable" | "signed-out" }
	| { readonly status: "signed-in"; readonly accountId: string };

interface AccessToken {
	readonly value: string;
	readonly subject: string;
	readonly renewAt: number;
}

interface Tokens {
	accessToken: AccessToken | null;
	renewal: Promise<AccessToken> | null;
}

const renewalLeadSeconds = 60;

@Service()
export class Session {
	private readonly http = inject(HttpClient);
	private readonly configuration = inject(CONFIGURATION);
	private readonly currentState = signal<SessionState>({ status: "restoring" });
	// Replaced as a whole when the session ends or starts over, so late answers only reach an object nobody reads anymore
	private tokens: Tokens = { accessToken: null, renewal: null };

	readonly state = this.currentState.asReadonly();

	async restore(): Promise<void> {
		const tokens: Tokens = { accessToken: null, renewal: null };
		this.tokens = tokens;
		// The sign-in page stays until the outcome is known, it shows the progress and a failure
		this.currentState.update((state) =>
			state.status === "signed-out" ? state : { status: "restoring" },
		);
		try {
			await this.renew();
			const { id } = await firstValueFrom(
				this.http.get<{ id: string }>(
					`${this.configuration.apiOrigin}/v1/users/me`,
				),
			);
			if (tokens === this.tokens) {
				this.currentState.set({ status: "signed-in", accountId: id });
			}
		} catch {
			if (tokens === this.tokens) {
				this.currentState.set({ status: "unavailable" });
			}
		}
	}

	async signOut(): Promise<void> {
		// The answer to a renewal can carry the cookie again
		await this.tokens.renewal?.catch(() => undefined);
		if (this.state().status === "signed-out") {
			return;
		}
		await firstValueFrom(
			this.http.post(
				`${this.configuration.authOrigin}/api/auth/sign-out`,
				null,
				{ credentials: "include" },
			),
		);
		this.end();
	}

	async accessToken(rejected?: string): Promise<string> {
		const { accessToken } = this.tokens;
		if (
			accessToken !== null &&
			accessToken.value !== rejected &&
			Date.now() < accessToken.renewAt
		) {
			return accessToken.value;
		}
		return (await this.renew()).value;
	}

	private renew(): Promise<AccessToken> {
		const { tokens } = this;
		tokens.renewal ??= this.requestAccessToken(tokens).finally(() => {
			tokens.renewal = null;
		});
		return tokens.renewal;
	}

	private async requestAccessToken(tokens: Tokens): Promise<AccessToken> {
		const { token } = await firstValueFrom(
			this.http.get<{ token: string }>(
				`${this.configuration.authOrigin}/api/auth/token`,
				{ credentials: "include" },
			),
		).catch((error: unknown) => {
			if (
				tokens === this.tokens &&
				error instanceof HttpErrorResponse &&
				error.status === 401
			) {
				this.end();
			}
			throw error;
		});
		if (tokens !== this.tokens) {
			throw new Error("The session ended during the renewal");
		}
		const accessToken = readAccessToken(token);
		if (
			tokens.accessToken !== null &&
			tokens.accessToken.subject !== accessToken.subject
		) {
			void this.restore();
			throw new Error("Another account signed in during the session");
		}
		tokens.accessToken = accessToken;
		return accessToken;
	}

	private end(): void {
		this.tokens = { accessToken: null, renewal: null };
		this.currentState.set({ status: "signed-out" });
	}
}

function readAccessToken(value: string): AccessToken {
	const [, payload] = value.split(".");
	const { sub, iat, exp } = JSON.parse(
		atob(payload.replaceAll("-", "+").replaceAll("_", "/")),
	) as { sub: string; iat: number; exp: number };
	return {
		value,
		subject: sub,
		// Counted from the receipt, so a wrong clock of the device does not matter
		renewAt: Date.now() + (exp - iat - renewalLeadSeconds) * 1000,
	};
}
