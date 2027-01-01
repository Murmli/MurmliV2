import { signal } from "@angular/core";
import { form, readonly } from "@angular/forms/signals";
import { validateReason } from "./reason";
import type { ChangeFailure } from "./stored-change";

interface Switch<Refusal extends string> {
	readonly isOn: () => boolean | undefined;
	readonly isOutdated: () => boolean;
	readonly reload: () => Promise<void>;
	readonly confirm: () => Promise<boolean> | undefined;
	readonly change: (
		isOn: boolean,
		reason: string,
	) => Promise<"saved" | ChangeFailure | Refusal>;
}

/** For something that a person switches on and off with a reason: its form and how the last change ended. */
export function createSwitchForm<Refusal extends string = never>({
	isOn,
	isOutdated,
	reload,
	confirm,
	change,
}: Switch<Refusal>) {
	const status = signal<
		"idle" | "saving" | "switched-on" | "switched-off" | ChangeFailure | Refusal
	>("idle");
	const isRefused = signal(false);
	const reason = signal("");
	const reasonForm = form(
		reason,
		(path) => {
			readonly(path, { when: () => status() === "saving" });
			validateReason(path);
		},
		{
			submission: {
				action: async () => {
					status.set("idle");
					const isWantedOn = !isOn();
					if (await confirm()) {
						status.set("saving");
						finish(isWantedOn, await change(isWantedOn, reason().trim()));
					}
				},
				onInvalid: () => {
					status.set("idle");
					isRefused.set(true);
					reasonForm().focusBoundControl();
				},
			},
		},
	);

	function finish(
		isWantedOn: boolean,
		outcome: "saved" | ChangeFailure | Refusal,
	): void {
		if (outcome === "saved") {
			status.set(isWantedOn ? "switched-on" : "switched-off");
			reasonForm().reset("");
			isRefused.set(false);
		} else {
			status.set(outcome);
		}
	}

	return {
		status: status.asReadonly(),
		isRefused: isRefused.asReadonly(),
		reason: reason.asReadonly(),
		reasonForm,
		async reload(): Promise<void> {
			// While an outcome is unknown, the state shown is the one from before the change
			const isWantedOn = !isOn();
			await reload();
			if (status() === "outcome-unknown" && !isOutdated()) {
				finish(isWantedOn, isOn() === isWantedOn ? "saved" : "failed");
			}
		},
	};
}
