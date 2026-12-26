import { effect, inject, Service, signal } from "@angular/core";
import { Title } from "@angular/platform-browser";
import { type RouterStateSnapshot, TitleStrategy } from "@angular/router";
import { Session } from "./session";

@Service()
export class SessionTitle extends TitleStrategy {
	private readonly pageTitle = signal<string | undefined>(undefined);

	constructor() {
		super();
		const session = inject(Session);
		const title = inject(Title);
		effect(() => {
			const pageTitle = this.pageTitle();
			title.setTitle(
				session.state().status === "signed-in" && pageTitle
					? pageTitle
					: "Murmli Admin",
			);
		});
	}

	override updateTitle(snapshot: RouterStateSnapshot): void {
		this.pageTitle.set(this.buildTitle(snapshot));
	}
}
