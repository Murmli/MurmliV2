import { Component, computed, inject } from "@angular/core";
import { type ActivatedRouteSnapshot, Router } from "@angular/router";
import { HlmBreadcrumbImports } from "@spartan-ng/helm/breadcrumb";
import { areas } from "../areas";

@Component({
	imports: [HlmBreadcrumbImports],
	selector: "app-breadcrumbs",
	templateUrl: "./breadcrumbs.html",
})
export class Breadcrumbs {
	private readonly router = inject(Router);
	/** From the area to the page, which is the last. */
	protected readonly trail = computed(() => {
		this.router.lastSuccessfulNavigation();
		// Not the address, it contains the id of an account
		const page = this.router.routerState.snapshot.root.firstChild;
		const trail = describePage(page);
		for (let route = page?.firstChild; route; route = route.firstChild) {
			// Its own title, without one a route takes over that of its parent
			const title = route.routeConfig?.title;
			if (typeof title === "string") {
				trail.push(title);
			}
		}
		return trail;
	});
}

function describePage(route: ActivatedRouteSnapshot | null): string[] {
	const path = `/${route?.routeConfig?.path}`;
	for (const area of areas) {
		const page = area.pages.find((page) => page.path === path);
		if (page) {
			return area.label ? [area.label, page.label] : [page.label];
		}
	}
	return route?.title ? [route.title] : [];
}
