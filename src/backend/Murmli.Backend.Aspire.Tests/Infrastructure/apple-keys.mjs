// Loaded into auth before its own code, so Apple tokens issued by the tests are valid and no test talks to Apple
const originalFetch = globalThis.fetch;

globalThis.fetch = async (input, init) => {
	const url = input instanceof Request ? input.url : String(input);
	return url === "https://appleid.apple.com/auth/keys"
		? new Response(process.env.APPLE_KEYS, {
				headers: { "content-type": "application/json" },
			})
		: originalFetch(input, init);
};
