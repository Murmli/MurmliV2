import { NgComponentOutlet } from "@angular/common";
import {
	Component,
	computed,
	type ElementRef,
	effect,
	inject,
	viewChild,
} from "@angular/core";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { CONFIGURATION } from "../../configuration";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { IdentityProviders } from "../identity-providers";
import { SignInAttempt } from "../sign-in-attempt";
import { TestUserSignIn } from "../test-user-sign-in/test-user-sign-in";

@Component({
	imports: [HlmButtonImports, Message, NgComponentOutlet, ProgressMessage],
	selector: "app-sign-in",
	templateUrl: "./sign-in.html",
})
export class SignIn {
	protected readonly attempt = inject(SignInAttempt);
	protected readonly providers = inject(IdentityProviders);
	// Only the define itself lets the bundler drop the form from a build without it
	protected readonly testUserSignIn =
		TEST_USER_SIGN_IN && inject(CONFIGURATION).testUserSignIn
			? TestUserSignIn
			: null;
	protected readonly isAppleBlocked = computed(
		() => this.attempt.running() || this.providers.apple.status() !== "ready",
	);
	private readonly googleButton =
		viewChild<ElementRef<HTMLElement>>("googleButton");

	constructor() {
		// Apple's popup can still fail after a sign-in with Google
		this.attempt.forgetFailure();
		void this.providers.google.load();
		if (this.testUserSignIn === null) {
			void this.providers.apple.load();
		}
		effect(() => {
			const container = this.googleButton()?.nativeElement;
			if (container) {
				this.providers.renderGoogleButton(container);
			}
		});
	}

	protected signInWithApple(): void {
		if (!this.isAppleBlocked()) {
			void this.providers.signInWithApple();
		}
	}
}
