import { type SchemaPath, validate } from "@angular/forms/signals";

// The API refuses anything beyond it
export const maximumReasonLength = 200;

/** Null for a reason that the API takes. */
export function findReasonError(entry: string): "missing" | "too-long" | null {
	const { length } = entry.trim();
	if (length === 0) {
		return "missing";
	}
	return length > maximumReasonLength ? "too-long" : null;
}

export function validateReason(path: SchemaPath<string>): void {
	validate(path, ({ value }) => {
		const kind = findReasonError(value());
		return kind ? { kind } : undefined;
	});
}
