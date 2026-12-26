import { HttpErrorResponse } from "@angular/common/http";

export function hasProblemType(
	error: unknown,
	name: string,
): error is HttpErrorResponse {
	return (
		error instanceof HttpErrorResponse &&
		error.error?.type === `tag:murmli.de,2026:${name}`
	);
}
