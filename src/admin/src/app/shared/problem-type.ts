import { HttpErrorResponse } from "@angular/common/http";

export function hasProblemType(error: unknown, type: string): boolean {
	return error instanceof HttpErrorResponse && error.error?.type === type;
}
