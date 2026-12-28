import { getCurrentAuthEndpointContext } from "@better-auth/core/context";

const entryPattern = /^(?:apple|google):[A-Za-z0-9._-]+$/;

const initialAdmins = parseInitialAdmins(process.env.INITIAL_ADMINS);

export async function isInitialAdmin(userId: string): Promise<boolean> {
	if (initialAdmins.size === 0) {
		return false;
	}
	const { context } = getCurrentAuthEndpointContext();
	const accounts = await context.internalAdapter.findAccounts(userId);
	return accounts.some(({ providerId, accountId }) =>
		initialAdmins.has(`${providerId}:${accountId}`),
	);
}

function parseInitialAdmins(value = ""): ReadonlySet<string> {
	const list = value.trim();
	// The AppHost passes "none" for a missing parameter
	if (list === "" || list === "none") {
		return new Set();
	}
	const entries = list.split(",").map((entry) => entry.trim());
	const unreadableIndex = entries.findIndex(
		(entry) => !entryPattern.test(entry),
	);
	if (unreadableIndex !== -1) {
		// The entries identify people, the message must not repeat them
		throw new Error(
			`The environment variable INITIAL_ADMINS is unreadable at entry ${unreadableIndex + 1}. Expected are entries of the form "apple:<id>" or "google:<id>", separated by commas, with ids of letters, digits, dots, underscores and hyphens.`,
		);
	}
	return new Set(entries);
}
