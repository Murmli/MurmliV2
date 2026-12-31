import { NgOptimizedImage } from "@angular/common";
import {
	afterRenderEffect,
	Component,
	computed,
	type ElementRef,
	inject,
	viewChild,
} from "@angular/core";
import { Router, RouterOutlet } from "@angular/router";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmSeparatorImports } from "@spartan-ng/helm/separator";
import { HlmSidebarImports, HlmSidebarService } from "@spartan-ng/helm/sidebar";
import { AccountMenu } from "./layout/account-menu/account-menu";
import { AiPauseNotice } from "./layout/ai-pause-notice/ai-pause-notice";
import { Breadcrumbs } from "./layout/breadcrumbs/breadcrumbs";
import { Navigation } from "./layout/navigation/navigation";
import { NoAccess } from "./no-access/no-access";
import { AdminAccess } from "./session/admin-access";
import { Session } from "./session/session";
import { Message } from "./shared/message/message";
import { ProgressMessage } from "./shared/progress-message/progress-message";
import { SignIn } from "./sign-in/sign-in/sign-in";

@Component({
	imports: [
		AccountMenu,
		AiPauseNotice,
		Breadcrumbs,
		HlmButtonImports,
		HlmSeparatorImports,
		HlmSidebarImports,
		Message,
		Navigation,
		NgOptimizedImage,
		NoAccess,
		ProgressMessage,
		RouterOutlet,
		SignIn,
	],
	selector: "app-root",
	templateUrl: "./app.html",
})
export class App {
	protected readonly session = inject(Session);
	protected readonly adminAccess = inject(AdminAccess);
	protected readonly sidebar = inject(HlmSidebarService);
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
}
