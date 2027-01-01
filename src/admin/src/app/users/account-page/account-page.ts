import {
	Component,
	type ElementRef,
	effect,
	Injector,
	inject,
	input,
	type OnInit,
	untracked,
	viewChild,
} from "@angular/core";
import {
	Router,
	RouterLink,
	RouterLinkActive,
	RouterOutlet,
} from "@angular/router";
import { NgIcon, provideIcons } from "@ng-icons/core";
import { lucideArrowLeft } from "@ng-icons/lucide";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { replaceLostFocus } from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { AccountStore } from "../account-store";
import { describeDay } from "../credit-correction-value";

@Component({
	host: { "(focusin)": "hasHadFocus = true" },
	imports: [
		HlmButtonImports,
		HlmCardImports,
		Message,
		NgIcon,
		ProgressMessage,
		RouterLink,
		RouterLinkActive,
		RouterOutlet,
	],
	providers: [AccountStore, provideIcons({ lucideArrowLeft })],
	selector: "app-account-page",
	templateUrl: "./account-page.html",
})
export class AccountPage implements OnInit {
	readonly accountId = input.required<string>();
	protected readonly store = inject(AccountStore);
	protected readonly describeDay = describeDay;
	protected hasHadFocus = false;
	private readonly router = inject(Router);
	private readonly injector = inject(Injector);
	private readonly heading =
		viewChild.required<ElementRef<HTMLElement>>("heading");

	constructor() {
		// Each of these replaces what may have held the focus, the heading stays
		effect(() => {
			this.store.isMissing();
			this.store.hasFailed();
			untracked(() => {
				// On the first page of the app nothing can lose the focus before the person has moved it there
				if (
					this.hasHadFocus ||
					this.router.lastSuccessfulNavigation()?.previousNavigation
				) {
					replaceLostFocus(this.injector, this.heading);
				}
			});
		});
	}

	ngOnInit(): void {
		this.load();
	}

	protected load(): void {
		void this.store.load(this.accountId());
	}
}
