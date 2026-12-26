import {
	HttpErrorResponse,
	type HttpInterceptorFn,
} from "@angular/common/http";
import { inject } from "@angular/core";
import { catchError, from, switchMap } from "rxjs";
import { CONFIGURATION } from "../configuration";
import { Session } from "./session";

export const accessTokenInterceptor: HttpInterceptorFn = (request, next) => {
	if (!request.url.startsWith(`${inject(CONFIGURATION).apiOrigin}/v1/`)) {
		return next(request);
	}
	const session = inject(Session);
	const send = (accessToken: string) =>
		next(
			request.clone({
				setHeaders: { Authorization: `Bearer ${accessToken}` },
			}),
		);
	return from(session.accessToken()).pipe(
		switchMap((accessToken) =>
			send(accessToken).pipe(
				catchError((error: unknown) => {
					if (error instanceof HttpErrorResponse && error.status === 401) {
						return from(session.accessToken(accessToken)).pipe(switchMap(send));
					}
					throw error;
				}),
			),
		),
	);
};
