export interface MinimumVersionChange {
	/** Null for no minimum version. */
	readonly oldVersion: string | null;
	readonly newVersion: string | null;
	readonly reason: string;
	readonly changedAt: number;
	readonly changedBy: string | null;
}

export interface PlatformMinimumVersion {
	readonly platform: string;
	/** Null while every version is supported. */
	readonly minimumVersion: string | null;
	/** The newest first. */
	readonly changes: readonly MinimumVersionChange[];
}

export interface MinimumVersionList {
	readonly appliesWithinSeconds: number;
	readonly platforms: readonly PlatformMinimumVersion[];
}
