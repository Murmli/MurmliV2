import { describeAction } from "../shared/ai-action-text";
import { describeKeyChange, describePosition } from "../shared/ai-key-text";
import {
	describePriceChange,
	describeState,
} from "../shared/ai-model-price-text";
import { describeModel } from "../shared/ai-model-text";
import { describeProvider } from "../shared/ai-provider-text";
import { describeSignedAmount } from "../shared/credit-amount-text";
import {
	describeMinimumVersion,
	describePlatform,
} from "../shared/minimum-version-text";
import { describeTitle, findSettingText } from "../shared/setting-text";
import { describeStoredText } from "../shared/setting-value-text";
import {
	describeLockChange,
	describePauseChange,
	describeRoleChange,
} from "../shared/switch-text";
import type { LoggedChange } from "./logged-change";

interface LoggedChangeText {
	readonly action: string;
	/** Missing when the action says it all. */
	readonly values?: { readonly old: string; readonly new: string };
	/** To the page that changes the value. Missing for a kind this page does not know yet and for a setting the server no longer knows. */
	readonly link?: string | readonly string[];
}

/** In the order of the navigation. */
const areaTexts: Record<LoggedChange["area"], string> = {
	creditCorrections: "Korrekturen von Credits",
	adminRole: "Rolle admin",
	aiLock: "Sperre der KI",
	accountLock: "Sperre eines Kontos",
	minimumAppVersion: "Mindestversion der App",
	billingSettings: "Einstellungen zu Abo und Credits",
	aiPrices: "Preise der KI",
	aiModels: "Modelle der KI",
	aiKeys: "Schlüssel der KI",
	aiPause: "Pause der KI",
};

export const areas = Object.entries(areaTexts).map(([key, label]) => ({
	key,
	label,
}));

/** The key itself for an area this page does not know yet. */
export function describeArea(key: string): string {
	return areas.find((area) => area.key === key)?.label ?? key;
}

export function describeLoggedChange(change: LoggedChange): LoggedChangeText {
	switch (change.area) {
		case "creditCorrections":
			return {
				action: `${describeSignedAmount(change.amount)} Credits`,
				link: ["/user", change.account.accountId, "credits"],
			};
		case "adminRole":
			return {
				action: describeRoleChange(change.isGranted),
				link: ["/user", change.account.accountId, "rolle"],
			};
		case "aiLock":
		case "accountLock":
			return {
				action: describeLockChange(change.isLocked),
				link: ["/user", change.account.accountId, "sperren"],
			};
		case "minimumAppVersion":
			return {
				action: describePlatform(change.platform),
				values: {
					old: describeMinimumVersion(change.oldVersion),
					new: describeMinimumVersion(change.newVersion),
				},
				link: "/mindestversion",
			};
		case "billingSettings": {
			const text = findSettingText(change.settingName);
			return {
				action: describeTitle(text),
				values: {
					old: describeStoredText(change.valueKind, change.oldValue),
					new: describeStoredText(change.valueKind, change.newValue),
				},
				link: change.valueKind === null ? undefined : text.page,
			};
		}
		case "aiPrices":
			return {
				action: `${describePriceChange(change)}: ${change.model}`,
				values: {
					old: describeState(change.oldState),
					new: describeState(change.newState),
				},
				link: "/ki-preise",
			};
		case "aiModels":
			return {
				action: describeAction(change.actionKind),
				values: {
					old: describeModel(change.oldModel),
					new: describeModel(change.newModel),
				},
				link: "/ki-modelle",
			};
		case "aiKeys":
			return {
				action: `${describeKeyChange(change)}, ${describeProvider(change.provider)}`,
				values: {
					old: describePosition(change.oldPosition),
					new: describePosition(change.newPosition),
				},
				link: "/ki-schluessel",
			};
		case "aiPause":
			return {
				action: describePauseChange(change.isPaused),
				link: "/ki-pause",
			};
		default:
			change satisfies never;
			return { action: "Diese Art einer Änderung kennt die Seite noch nicht." };
	}
}
