import { Service } from "@angular/core";
import {
	type ActivatedRouteSnapshot,
	BaseRouteReuseStrategy,
} from "@angular/router";

/** Another parameter in the path, such as another account, is another page, on which nothing of the previous one may remain. */
@Service()
export class PageReuse extends BaseRouteReuseStrategy {
	override shouldReuseRoute(
		future: ActivatedRouteSnapshot,
		current: ActivatedRouteSnapshot,
	): boolean {
		return (
			super.shouldReuseRoute(future, current) &&
			Object.entries(future.params).every(
				([name, value]) => value === current.params[name],
			)
		);
	}
}
