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
import {
	Router,
	RouterLink,
	RouterLinkActive,
	RouterOutlet,
} from "@angular/router";
import { NoAccess } from "./no-access/no-access";
import { AdminAccess } from "./session/admin-access";
import { Session, type SessionState } from "./session/session";
import { ProgressMessage } from "./shared/progress-message/progress-message";
import { SignIn } from "./sign-in/sign-in/sign-in";

@Component({
	imports: [
		NgOptimizedImage,
		NoAccess,
		ProgressMessage,
		RouterLink,
		RouterLinkActive,
		RouterOutlet,
		SignIn,
	],
	selector: "app-root",
	templateUrl: "./app.html",
})
export class App {
	protected readonly session = inject(Session);
	protected readonly adminAccess = inject(AdminAccess);
	protected readonly signOutStatus = linkedSignal<
		SessionState,
		"idle" | "running" | "failed"
	>({ source: this.session.state, computation: () => "idle" });
	private readonly router = inject(Router);
	private readonly main = viewChild.required<ElementRef<HTMLElement>>("main");

	constructor() {
		void this.session.restore();
		// A failed sign-in sets a new signed-out state, which must not pull the focus off the button
		const status = computed(() => {
			const state = this.session.state();
			return state.status === "signed-in"
				? this.adminAccess.state()
				: state.status;
		});
		let isLoaded = false;
		let previous = status();
		afterRenderEffect(() => {
			const current = status();
			// A navigation can remove the element with the focus as well
			this.router.lastSuccessfulNavigation();
			isLoaded ||= previous === "checking" && current === "signed-out";
			if (isLoaded && document.activeElement === document.body) {
				this.main().nativeElement.focus({ preventScroll: true });
			}
			isLoaded ||= current !== "restoring" && current !== "checking";
			previous = current;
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
