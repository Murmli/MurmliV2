import { NgOptimizedImage } from "@angular/common";
import {
	afterRenderEffect,
	Component,
	computed,
	type ElementRef,
	inject,
	linkedSignal,
	viewChild,
} from "@angular/core";
import { RouterLink, RouterOutlet } from "@angular/router";
import { Session, type SessionState } from "./session/session";
import { SignIn } from "./sign-in/sign-in";

@Component({
	imports: [NgOptimizedImage, RouterLink, RouterOutlet, SignIn],
	selector: "app-root",
	templateUrl: "./app.html",
})
export class App {
	protected readonly session = inject(Session);
	protected readonly signOutStatus = linkedSignal<
		SessionState,
		"idle" | "running" | "failed"
	>({ source: this.session.state, computation: () => "idle" });
	private readonly main = viewChild.required<ElementRef<HTMLElement>>("main");

	constructor() {
		void this.session.restore();
		// A failed sign-in sets a new signed-out state, which must not pull the focus off the button
		const status = computed(() => this.session.state().status);
		let isRestored = false;
		afterRenderEffect(() => {
			const current = status();
			if (isRestored) {
				this.main().nativeElement.focus();
			}
			isRestored ||= current !== "restoring";
		});
	}

	protected async signOut(): Promise<void> {
		if (this.signOutStatus() === "running") {
			return;
		}
		this.signOutStatus.set("running");
		try {
			await this.session.signOut();
		} catch {
			this.signOutStatus.set("failed");
		}
	}
}
