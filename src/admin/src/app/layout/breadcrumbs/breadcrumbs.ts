import { Component, computed, inject } from "@angular/core";
import { Router } from "@angular/router";
import { HlmBreadcrumbImports } from "@spartan-ng/helm/breadcrumb";
import { areas } from "../areas";

@Component({
	imports: [HlmBreadcrumbImports],
	selector: "app-breadcrumbs",
	templateUrl: "./breadcrumbs.html",
})
export class Breadcrumbs {
	private readonly router = inject(Router);
	protected readonly trail = computed(() => {
		this.router.lastSuccessfulNavigation();
		// Not the address, it can go on below the page, such as with the id of an account
		const route = this.router.routerState.snapshot.root.firstChild;
		const path = `/${route?.routeConfig?.path}`;
		for (const area of areas) {
			const page = area.pages.find((page) => page.path === path);
			if (page) {
				return { area: area.label, page: page.label };
			}
		}
		return { page: route?.title };
	});
}
