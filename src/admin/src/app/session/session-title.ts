import { effect, inject, Service, signal } from "@angular/core";
import { Title } from "@angular/platform-browser";
import { type RouterStateSnapshot, TitleStrategy } from "@angular/router";
import { AdminAccess } from "./admin-access";

@Service()
export class SessionTitle extends TitleStrategy {
	private readonly pageTitle = signal<string | undefined>(undefined);

	constructor() {
		super();
		const adminAccess = inject(AdminAccess);
		const title = inject(Title);
		effect(() => {
			const pageTitle = this.pageTitle();
			title.setTitle(
				adminAccess.state() === "granted" && pageTitle
					? `${pageTitle} – Murmli Admin`
					: "Murmli Admin",
			);
		});
	}

	override updateTitle(snapshot: RouterStateSnapshot): void {
		this.pageTitle.set(this.buildTitle(snapshot));
	}
}
