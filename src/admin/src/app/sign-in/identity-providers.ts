import { DOCUMENT, inject, Service, signal } from "@angular/core";
import { CONFIGURATION } from "../configuration";
import { SignInAttempt } from "./sign-in-attempt";

declare const AppleID: {
	readonly auth: {
		init(options: {
			clientId: string;
			redirectURI: string;
			usePopup: boolean;
		}): void;
		signIn(): Promise<{ authorization: { id_token: string } }>;
	};
};

declare const google: {
	readonly accounts: {
		readonly id: {
			initialize(options: {
				client_id: string;
				callback: (response: { credential: string }) => void;
			}): void;
			renderButton(
				parent: HTMLElement,
				options: Record<string, string | number>,
			): void;
		};
	};
};

const appleCancellations = new Set([
	"user_cancelled_authorize",
	"popup_closed_by_user",
	"user_trigger_new_signin_flow",
]);

class ProviderScript {
	private readonly currentStatus = signal<
		"absent" | "loading" | "ready" | "failed"
	>("absent");

	readonly status = this.currentStatus.asReadonly();

	constructor(
		private readonly document: Document,
		private readonly source: string,
		private readonly initialize: () => void,
	) {}

	async load(): Promise<void> {
		if (this.status() === "loading" || this.status() === "ready") {
			return;
		}
		this.currentStatus.set("loading");
		const script = this.document.createElement("script");
		script.src = this.source;
		try {
			await new Promise((resolve, reject) => {
				script.onload = resolve;
				script.onerror = reject;
				this.document.head.append(script);
			});
			this.initialize();
			this.currentStatus.set("ready");
		} catch {
			script.remove();
			this.currentStatus.set("failed");
		}
	}
}

@Service()
export class IdentityProviders {
	private readonly document = inject(DOCUMENT);
	private readonly configuration = inject(CONFIGURATION);
	private readonly attempt = inject(SignInAttempt);

	readonly apple = new ProviderScript(
		this.document,
		"https://appleid.cdn-apple.com/appleauth/static/jsapi/appleid/1/de_DE/appleid.auth.js",
		() =>
			AppleID.auth.init({
				clientId: this.configuration.appleServicesId,
				redirectURI: `${this.document.location.origin}/`,
				usePopup: true,
			}),
	);
	readonly google = new ProviderScript(
		this.document,
		"https://accounts.google.com/gsi/client?hl=de",
		() =>
			google.accounts.id.initialize({
				client_id: this.configuration.googleWebClientId,
				callback: ({ credential }) => void this.signIn("google", credential),
			}),
	);

	async signInWithApple(): Promise<void> {
		this.attempt.forgetFailure();
		let identityToken: string;
		try {
			// Browsers only allow the popup during the click, so nothing may be awaited before
			const { authorization } = await AppleID.auth.signIn();
			identityToken = authorization.id_token;
		} catch (error) {
			const code = (error as { error?: string } | undefined)?.error ?? "";
			if (!appleCancellations.has(code)) {
				this.attempt.reportFailure(
					code === "popup_blocked_by_browser" ? "popup-blocked" : "failed",
				);
			}
			return;
		}
		await this.signIn("apple", identityToken);
	}

	renderGoogleButton(container: HTMLElement): void {
		google.accounts.id.renderButton(container, {
			type: "standard",
			theme: "outline",
			size: "large",
			text: "signin_with",
			shape: "rectangular",
			width: 300,
			locale: "de",
		});
	}

	private signIn(provider: "apple" | "google", token: string): Promise<void> {
		return this.attempt.start("/api/auth/sign-in/social", {
			provider,
			idToken: { token },
		});
	}
}
