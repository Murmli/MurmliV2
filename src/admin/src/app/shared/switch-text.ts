export function describePauseChange(isPaused: boolean): string {
	return isPaused ? "Pausiert" : "Gestartet";
}

export function describeRoleChange(isGranted: boolean): string {
	return isGranted ? "Vergeben" : "Entzogen";
}

export function describeLockChange(isLocked: boolean): string {
	return isLocked ? "Gesperrt" : "Aufgehoben";
}
