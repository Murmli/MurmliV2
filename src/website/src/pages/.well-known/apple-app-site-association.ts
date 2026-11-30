import { APPLE_APP_ID } from "astro:env/server";
import type { APIRoute } from "astro";

export const GET: APIRoute = () =>
	Response.json({
		applinks: {
			details: [{ appIDs: [APPLE_APP_ID], components: [{ "/": "/invite" }] }],
		},
	});
