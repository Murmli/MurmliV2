import { runWithTransaction } from "@better-auth/core/context";
import { revokeAppleRefreshToken } from "./apple-tokens.ts";
import { auth } from "./auth.ts";

export async function userExists(email: string): Promise<boolean> {
	const context = await auth.$context;
	return (await context.internalAdapter.findUserByEmail(email)) !== null;
}

export async function createCredentialUser(
	email: string,
	name: string,
	password: string,
	id?: string,
): Promise<void> {
	const context = await auth.$context;
	const { minPasswordLength, maxPasswordLength } = context.password.config;
	if (
		password.length < minPasswordLength ||
		password.length > maxPasswordLength
	) {
		throw new Error(
			`The password must be between ${minPasswordLength} and ${maxPasswordLength} characters long.`,
		);
	}
	const passwordHash = await context.password.hash(password);
	await runWithTransaction(context.adapter, async () => {
		const user = await context.internalAdapter.createUser(
			{ id, email, name, emailVerified: true },
			{ method: "admin" },
		);
		await context.internalAdapter.linkAccount({
			userId: user.id,
			providerId: "credential",
			accountId: user.id,
			password: passwordHash,
		});
	});
}

export async function deleteUser(
	userId: string,
): Promise<{ appleRevocationFailed: boolean }> {
	const context = await auth.$context;
	const appleAccount = await runWithTransaction(context.adapter, async () => {
		if (!(await context.internalAdapter.findUserById(userId))) {
			return undefined;
		}
		const accounts = await context.internalAdapter.findAccounts(userId);
		await context.internalAdapter.deleteUser(userId);
		return accounts.find(({ providerId }) => providerId === "apple");
	});
	return {
		appleRevocationFailed:
			appleAccount !== undefined &&
			!(await revokeAppleRefreshToken(appleAccount.refreshToken, context)),
	};
}
