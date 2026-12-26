import { NgOptimizedImage } from "@angular/common";
import { Component, effect, inject, input, untracked } from "@angular/core";
import { Router, RouterLink, RouterLinkActive } from "@angular/router";
import { NgIcon, provideIcons } from "@ng-icons/core";
import { lucideX } from "@ng-icons/lucide";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmSidebarImports, HlmSidebarService } from "@spartan-ng/helm/sidebar";
import { areas } from "../areas";

@Component({
	host: { class: "contents" },
	imports: [
		HlmButtonImports,
		HlmSidebarImports,
		NgIcon,
		NgOptimizedImage,
		RouterLink,
		RouterLinkActive,
	],
	providers: [provideIcons({ lucideX })],
	selector: "app-navigation",
	templateUrl: "./navigation.html",
})
export class Navigation {
	/** False while the access is checked: the sidebar keeps its place without offering a page. */
	readonly hasPages = input.required<boolean>();
	protected readonly areas = areas;
	protected readonly sidebar = inject(HlmSidebarService);

	constructor() {
		const router = inject(Router);
		// A step back or the end of the session takes the sheet of the phone away without telling its service
		effect(() => {
			router.lastSuccessfulNavigation();
			untracked(() => this.sidebar.setOpenMobile(false));
		});
	}
}
