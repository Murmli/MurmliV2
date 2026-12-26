import { adminOrigin, auth } from "./auth.ts";

const tokenPath = "/api/auth/token";
const signOutPath = "/api/auth/sign-out";

const endpoints = new Set([
	"POST /api/auth/sign-in/social",
	`GET ${tokenPath}`,
	`POST ${signOutPath}`,
	// Only local runs and tests have a user with a password for the admin area
	...(process.env.SEED_USER_EMAIL ? ["POST /api/auth/sign-in/email"] : []),
]);

export async function handleAdminRequest(request: Request): Promise<Response> {
	const headers = new Headers({
		"access-control-allow-origin": adminOrigin,
		"access-control-allow-credentials": "true",
		"cache-control": "no-store",
		vary: "Origin",
	});
	if (request.method === "OPTIONS") {
		headers.set("access-control-allow-headers", "content-type");
		return new Response(null, { status: 204, headers });
	}

	const { pathname } = new URL(request.url);
	if (!endpoints.has(`${request.method} ${pathname}`)) {
		return new Response(null, { status: 404, headers });
	}

	const response = await auth.handler(request);
	// Better Auth hides database errors: sign-out answers 200 and the token endpoint 401 although the session lives on
	if (
		(pathname === signOutPath ||
			(pathname === tokenPath && response.status === 401)) &&
		(await auth.api.getSession({ headers: request.headers }))
	) {
		return new Response(null, { status: 500, headers });
	}
	for (const cookie of response.headers.getSetCookie()) {
		headers.append("set-cookie", cookie);
	}
	// Better Auth repeats the session in bodies and in the header set-auth-token, scripts only get the access token
	if (pathname === tokenPath && response.ok) {
		const { token } = await response.json();
		return Response.json({ token }, { headers });
	}
	return new Response(null, { status: response.status, headers });
}
