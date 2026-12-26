import { Component, computed, input } from "@angular/core";
import { NgIcon } from "@ng-icons/core";
import {
	lucideCircleAlert,
	lucideCircleCheck,
	lucideTriangleAlert,
} from "@ng-icons/lucide";

const looks = {
	success: { svg: lucideCircleCheck, icon: "text-success", text: "" },
	warning: { svg: lucideTriangleAlert, icon: "warning-icon", text: "" },
	error: { svg: lucideCircleAlert, icon: "", text: "text-destructive" },
};

/** An outcome or a warning. The element of an outcome sets the role: alert or status. */
@Component({
	host: {
		class: "flex gap-2 text-left text-sm font-medium",
		"[class]": "look().text",
	},
	imports: [NgIcon],
	selector: "[appMessage]",
	templateUrl: "./message.html",
})
export class Message {
	readonly kind = input.required<keyof typeof looks>({ alias: "appMessage" });
	protected readonly look = computed(() => looks[this.kind()]);
}
