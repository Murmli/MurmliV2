import type { HttpInterceptorFn } from "@angular/common/http";
import { inject } from "@angular/core";
import { tap } from "rxjs";
import { CONFIGURATION } from "../configuration";
import { hasProblemType } from "../shared/problem-type";
import { AdminAccess } from "./admin-access";
import { Session } from "./session";

export const adminAccessInterceptor: HttpInterceptorFn = (request, next) => {
	if (!request.url.startsWith(`${inject(CONFIGURATION).apiOrigin}/v1/admin/`)) {
		return next(request);
	}
	const session = inject(Session);
	const adminAccess = inject(AdminAccess);
	const requestedIn = session.state();
	return next(request).pipe(
		tap({
			error: (error: unknown) => {
				if (
					hasProblemType(error, "admin-access-missing") &&
					error.status === 403 &&
					// A late answer for the previous account says nothing about the current one
					session.state() === requestedIn
				) {
					adminAccess.markMissing();
				}
			},
		}),
	);
};
