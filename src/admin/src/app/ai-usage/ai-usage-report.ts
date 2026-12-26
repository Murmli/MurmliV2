import type { Period } from "./period";

export interface AiUsageSum {
	readonly answers: number;
	readonly inputTokens: number;
	readonly outputTokens: number;
}

export interface AiUsageGroup {
	readonly model: string;
	readonly actionKind: string;
	readonly sum: AiUsageSum;
}

export interface AiUsageReport extends Period {
	readonly total: AiUsageSum;
	/** Every day of the period, also those without usage. */
	readonly days: readonly {
		readonly day: string;
		readonly sum: AiUsageSum;
		readonly groups: readonly AiUsageGroup[];
	}[];
	readonly groups: readonly AiUsageGroup[];
}
