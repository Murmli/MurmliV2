import {
	ANDROID_APPLICATION_ID,
	ANDROID_CERTIFICATE_FINGERPRINTS,
} from "astro:env/server";
import type { APIRoute } from "astro";

export const GET: APIRoute = () =>
	Response.json([
		{
			relation: ["delegate_permission/common.handle_all_urls"],
			target: {
				namespace: "android_app",
				package_name: ANDROID_APPLICATION_ID,
				sha256_cert_fingerprints: ANDROID_CERTIFICATE_FINGERPRINTS.split(","),
			},
		},
	]);
