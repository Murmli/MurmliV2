import type { KeyChange } from "../shared/ai-key-text";
import type { PriceChange } from "../shared/ai-model-price-text";
import type { AiModelChoice } from "../shared/ai-model-text";
import type { SettingKind } from "../shared/setting-value-text";

export interface ListedAccount {
	readonly accountId: string;
	readonly displayName: string | null;
}

/** What every kind has, also one this page does not know yet. */
interface Change<Area extends string, Account = null> {
	readonly area: Area;
	readonly changedAt: number;
	readonly changedBy: string | null;
	readonly reason: string | null;
	/** The one the change concerns, not the one of the person who made it. */
	readonly account: Account;
}

/** Each kind has the details of its own history. */
export type LoggedChange =
	| (Change<"creditCorrections", ListedAccount> & { readonly amount: number })
	| (Change<"adminRole", ListedAccount> & { readonly isGranted: boolean })
	| (Change<"aiLock" | "accountLock", ListedAccount> & {
			readonly isLocked: boolean;
	  })
	| (Change<"minimumAppVersion"> & {
			readonly platform: string;
			readonly oldVersion: string | null;
			readonly newVersion: string | null;
	  })
	| (Change<"billingSettings"> & {
			readonly settingName: string;
			/** Null for a setting the server no longer knows. */
			readonly valueKind: SettingKind | null;
			readonly oldValue: string | null;
			readonly newValue: string;
	  })
	| (Change<"aiPrices"> & PriceChange & { readonly model: string })
	| (Change<"aiModels"> & {
			readonly actionKind: string;
			readonly oldModel: AiModelChoice | null;
			readonly newModel: AiModelChoice;
	  })
	| (Change<"aiKeys"> & KeyChange & { readonly provider: string })
	| (Change<"aiPause"> & { readonly isPaused: boolean });

export interface ChangeLogPage {
	/** The newest first. */
	readonly entries: readonly LoggedChange[];
	/** Of the next older ones, null if there are none. */
	readonly nextCursor: string | null;
}
