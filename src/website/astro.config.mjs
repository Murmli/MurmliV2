import { defineConfig, envField } from "astro/config";

export default defineConfig({
	output: "static",
	build: { inlineStylesheets: "never" },
	devToolbar: { enabled: false },
	env: {
		schema: {
			APPLE_APP_ID: envField.string({ context: "server", access: "public" }),
			ANDROID_APPLICATION_ID: envField.string({
				context: "server",
				access: "public",
			}),
			ANDROID_CERTIFICATE_FINGERPRINTS: envField.string({
				context: "server",
				access: "public",
			}),
		},
	},
});
