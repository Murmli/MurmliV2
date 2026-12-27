import {
	Component,
	computed,
	ElementRef,
	Injector,
	inject,
	signal,
	viewChild,
} from "@angular/core";
import { NgIcon, provideIcons } from "@ng-icons/core";
import {
	lucideArrowDown,
	lucideArrowUp,
	lucideHistory,
	lucidePlus,
	lucideTrash2,
	lucideTriangleAlert,
} from "@ng-icons/lucide";
import { HlmBadgeImports } from "@spartan-ng/helm/badge";
import { HlmButtonImports } from "@spartan-ng/helm/button";
import { HlmCardImports } from "@spartan-ng/helm/card";
import { HlmTableImports } from "@spartan-ng/helm/table";
import { aiProviders, describeProvider } from "../../shared/ai-provider-text";
import { ChangeHistory } from "../../shared/change-history/change-history";
import { ConfirmDialog } from "../../shared/confirm-dialog/confirm-dialog";
import { describeSeconds } from "../../shared/duration";
import {
	replaceLostFocus,
	replaceLostFocusAfter,
} from "../../shared/lost-focus";
import { Message } from "../../shared/message/message";
import { ProgressMessage } from "../../shared/progress-message/progress-message";
import { type AiKey, moveKey } from "../ai-key";
import { AiKeyEditor } from "../ai-key-editor/ai-key-editor";
import { AiKeyFailure } from "../ai-key-failure/ai-key-failure";
import { AiKeyStore, type AiKeyFailure as Failure } from "../ai-key-store";
import {
	describeChange,
	describeKey,
	describeLastCharacters,
	describePosition,
} from "../ai-key-value";

interface PlannedChange {
	readonly status: "moving" | "removing";
	readonly key: AiKey;
	readonly before: readonly AiKey[];
	readonly after: readonly AiKey[];
}

@Component({
	imports: [
		AiKeyEditor,
		AiKeyFailure,
		ChangeHistory,
		ConfirmDialog,
		HlmBadgeImports,
		HlmButtonImports,
		HlmCardImports,
		HlmTableImports,
		Message,
		NgIcon,
		ProgressMessage,
	],
	providers: [
		AiKeyStore,
		provideIcons({
			lucideArrowDown,
			lucideArrowUp,
			lucideHistory,
			lucidePlus,
			lucideTrash2,
			lucideTriangleAlert,
		}),
	],
	selector: "app-ai-keys",
	templateUrl: "./ai-keys.html",
})
export class AiKeys {
	protected readonly describeKey = describeKey;
	protected readonly describeLastCharacters = describeLastCharacters;
	protected readonly describePosition = describePosition;
	protected readonly describeProvider = describeProvider;
	protected readonly store = inject(AiKeyStore);
	protected readonly page = computed(() => {
		if (!this.store.list.hasValue()) {
			return null;
		}
		const { appliesWithinSeconds, keys, changes } = this.store.list.value();
		const providers = new Set([
			...aiProviders,
			...[...keys, ...changes].map(({ provider }) => provider),
		]);
		return {
			appliesWithin: describeSeconds(appliesWithinSeconds),
			hasUnreadableKey: keys.some(({ isReadable }) => !isReadable),
			groups: [...providers].map((provider) => ({
				provider,
				keys: this.store.findKeys(provider),
				history: changes
					.filter((change) => change.provider === provider)
					.map((change) => ({
						action: describeChange(change),
						oldValue: change.oldPosition,
						newValue: change.newPosition,
						changedAt: change.changedAt,
						changedBy: change.changedBy,
					})),
			})),
		};
	});
	protected readonly isRefreshing = signal(false);
	protected readonly isAdding = signal(false);
	/** The provider whose history is open. */
	protected readonly openHistory = signal<string | null>(null);
	/** What the confirmation shows. */
	protected readonly planned = signal<PlannedChange | null>(null);
	/** Of the last change, here and not in its row, which moves or disappears. */
	protected readonly status = signal<
		"idle" | PlannedChange["status"] | "saved" | Failure
	>("idle");
	protected readonly isBusy = computed(
		() => this.status() === "moving" || this.status() === "removing",
	);
	private readonly injector = inject(Injector);
	private readonly heading =
		viewChild.required<ElementRef<HTMLElement>>("heading");
	private readonly addButton = viewChild<ElementRef<HTMLElement>>("addButton");

	constructor() {
		replaceLostFocusAfter(this.store.isOutdated, this.heading);
	}

	protected async refresh(): Promise<void> {
		if (!this.isRefreshing()) {
			this.isRefreshing.set(true);
			await this.store.refresh();
			this.isRefreshing.set(false);
		}
	}

	protected add(): void {
		if (!this.isBusy()) {
			this.status.set("idle");
			this.isAdding.set(true);
		}
	}

	protected finishAdding(isSaved: boolean): void {
		this.status.set(isSaved ? "saved" : "idle");
		this.isAdding.set(false);
		replaceLostFocus(this.injector, this.addButton);
	}

	protected move(
		keys: readonly AiKey[],
		from: number,
		to: number,
		dialog: ConfirmDialog,
		button: HTMLElement,
	): Promise<void> {
		return this.change(
			{
				status: "moving",
				key: keys[from],
				before: keys,
				after: moveKey(keys, from, to),
			},
			() => this.store.move(keys, from, to),
			dialog,
			button,
		);
	}

	protected remove(
		keys: readonly AiKey[],
		key: AiKey,
		dialog: ConfirmDialog,
		button: HTMLElement,
	): Promise<void> {
		return this.change(
			{
				status: "removing",
				key,
				before: keys,
				after: keys.filter(({ id }) => id !== key.id),
			},
			() => this.store.remove(key, keys),
			dialog,
			button,
		);
	}

	private async change(
		planned: PlannedChange,
		send: () => Promise<"saved" | Failure>,
		dialog: ConfirmDialog,
		button: HTMLElement,
	): Promise<void> {
		if (this.isBusy()) {
			return;
		}
		this.status.set("idle");
		this.planned.set(planned);
		if (await dialog.confirm()) {
			this.status.set(planned.status);
			this.status.set(await send());
			// Angular takes a row out to move it, and the button loses the focus
			replaceLostFocus(this.injector, () =>
				button.isConnected ? new ElementRef(button) : this.heading(),
			);
		}
	}
}
