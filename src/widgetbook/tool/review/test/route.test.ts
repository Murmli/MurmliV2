import assert from "node:assert/strict";
import { test } from "node:test";
import { phoneDevices } from "../src/devices.ts";
import { routeFor } from "../src/route.ts";

test("routeFor encodes the device label twice for iPhone 13, Light and de", () => {
	const route = routeFor({
		path: "components/lists/listentry/menu-states",
		device: phoneDevices[0],
		theme: "Light",
		language: "de",
	});

	assert.equal(
		route,
		"#/?path=components/lists/listentry/menu-states&preview&viewport=%7Bname%3AiPhone%252013%7D&theme=%7Bname%3ALight%7D&language=%7Bname%3Ade%7D",
	);
});
