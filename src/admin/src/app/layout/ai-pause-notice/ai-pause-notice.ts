import { Component, inject } from "@angular/core";
import { RouterLink } from "@angular/router";
import { Message } from "../../shared/message/message";
import { AiPauseNoticeStore } from "../ai-pause-notice-store";

/** Above every page that has to do with the AI, so nobody forgets the pause. */
@Component({
	host: { class: "block" },
	imports: [Message, RouterLink],
	providers: [AiPauseNoticeStore],
	selector: "app-ai-pause-notice",
	templateUrl: "./ai-pause-notice.html",
})
export class AiPauseNotice {
	protected readonly store = inject(AiPauseNoticeStore);
}
