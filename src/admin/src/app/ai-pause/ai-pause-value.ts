import type { AiPauseChange } from "./ai-pause-details";

export function describePauseChange({ isPaused }: AiPauseChange): string {
	return isPaused ? "Pausiert" : "Gestartet";
}
