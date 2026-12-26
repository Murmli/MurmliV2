import { httpResource } from "@angular/common/http";
import { computed, inject, linkedSignal, Service } from "@angular/core";
import { CONFIGURATION } from "../configuration";
import { Session } from "./session";

@Service()
export class AdminAccess {
	private readonly session = inject(Session);
	private readonly configuration = inject(CONFIGURATION);
	private readonly check = httpResource(() =>
		this.session.state().status === "signed-in"
			? `${this.configuration.apiOrigin}/v1/admin/access`
			: undefined,
	);
	private readonly isMissing = linkedSignal({
		source: this.session.state,
		computation: () => false,
	});

	readonly state = computed(() => {
		if (this.isMissing()) {
			return "missing";
		}
		switch (this.check.status()) {
			case "resolved":
				return "granted";
			case "error":
				return "unavailable";
			default:
				return "checking";
		}
	});

	markMissing(): void {
		this.isMissing.set(true);
	}
}
