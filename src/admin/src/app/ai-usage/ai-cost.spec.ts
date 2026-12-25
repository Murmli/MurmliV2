import { describeCost } from "./ai-cost";

describe("describeCost", () => {
	it.each([
		[1234.5, true, "1.234,50 $"],
		[0.12345, true, "0,1235 $"],
		[0.0001, true, "0,0001 $"],
		[0.00009, true, "unter 0,0001 $"],
		[0, true, "0,00 $"],
		[7, false, "7,00 $ (unvollständig)"],
		[0.00001, false, "unter 0,0001 $ (unvollständig)"],
		[null, false, "Preis fehlt"],
	])("shows %s with complete prices %s as %s", (cost, isComplete, text) => {
		expect(describeCost(cost, isComplete).replaceAll("\u00a0", " ")).toBe(text);
	});
});
