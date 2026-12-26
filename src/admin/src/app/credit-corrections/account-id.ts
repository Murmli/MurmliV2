import type { CanMatchFn } from "@angular/router";

const uuid = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;

/** Without matrix parameters, one named accountId would replace the id in the path. */
export const isAccountId: CanMatchFn = (_route, [{ path, parameters }]) =>
	uuid.test(path) && Object.keys(parameters).length === 0;
