import type { AdminRoleChange } from "./account";

export function describeRoleChange({ isGranted }: AdminRoleChange): string {
	return isGranted ? "Vergeben" : "Entzogen";
}
