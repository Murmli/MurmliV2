export interface AiPauseChange {
	readonly isPaused: boolean;
	readonly reason: string;
	readonly changedAt: number;
	readonly changedBy: string | null;
}

/** Of the pause for all accounts. The lock of a single one is independent of it. */
export interface AiPauseDetails {
	readonly isPaused: boolean;
	readonly appliesWithinSeconds: number;
	/** The newest first. */
	readonly changes: readonly AiPauseChange[];
}
