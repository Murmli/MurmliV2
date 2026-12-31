// Loaded into auth before its own code, so Apple tokens issued by the tests are valid and no test talks to Apple
const originalFetch = globalThis.fetch;

globalThis.fetch = async (input, init) => {
	const url = new URL(input instanceof Request ? input.url : input);
	if (url.hostname !== "appleid.apple.com") {
		return originalFetch(input, init);
	}
	switch (url.href) {
		case "https://appleid.apple.com/auth/keys":
			return new Response(process.env.APPLE_KEYS, {
				headers: { "content-type": "application/json" },
			});
		case "https://appleid.apple.com/auth/token":
		case "https://appleid.apple.com/auth/revoke":
			return originalFetch(
				new URL(url.pathname, process.env.APPLE_TOKEN_SERVER),
				init,
			);
		default:
			throw new Error(`The tests do not replace ${url.origin}${url.pathname}.`);
	}
};
