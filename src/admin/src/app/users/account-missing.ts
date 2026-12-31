import { hasProblemType } from "../shared/problem-type";

export function isAccountMissing(error: unknown): boolean {
	return (
		hasProblemType(error, "account-not-found") ||
		hasProblemType(error, "account-gone")
	);
}
