import { Component, inject, signal } from "@angular/core";
import { FormField, FormRoot, form } from "@angular/forms/signals";
import { SignInAttempt } from "../sign-in-attempt";

@Component({
	imports: [FormField, FormRoot],
	selector: "app-test-user-sign-in",
	templateUrl: "./test-user-sign-in.html",
})
export class TestUserSignIn {
	protected readonly attempt = inject(SignInAttempt);
	protected readonly signInForm = form(signal({ email: "", password: "" }), {
		submission: {
			action: (field) =>
				this.attempt.start("/api/auth/sign-in/email", field().value()),
		},
	});
}
