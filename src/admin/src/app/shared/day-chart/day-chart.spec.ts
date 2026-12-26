import { type ComponentFixture, TestBed } from "@angular/core/testing";
import { provideBackend } from "../../../testing/backend";
import { DayChart } from "./day-chart";

describe("DayChart", () => {
	let chart: ComponentFixture<DayChart>;
	let element: HTMLElement;

	beforeEach(() => {
		TestBed.configureTestingModule({ providers: provideBackend() });
		chart = TestBed.createComponent(DayChart);
		element = chart.nativeElement;
	});

	/** The first value belongs to the first of March, a value in a list is incomplete. */
	function show(
		values: (number | null | [number])[],
		label = "Antworten",
	): void {
		chart.componentRef.setInput("label", label);
		chart.componentRef.setInput(
			"describeValue",
			(value: number | null, isComplete: boolean) =>
				`${value?.toLocaleString("de-DE") ?? "unbekannt"}${isComplete ? "" : "*"}`,
		);
		chart.componentRef.setInput(
			"values",
			values.map((value, index) => ({
				day: `2026-03-${`${index + 1}`.padStart(2, "0")}`,
				value: Array.isArray(value) ? value[0] : value,
				isComplete: typeof value === "number",
			})),
		);
		chart.detectChanges();
	}

	/** Only what lies inside of the drawing, which ends at 100. */
	const readHeights = () =>
		Array.from(element.querySelectorAll("svg g:last-of-type rect"), (bar) => {
			const top = Number(bar.getAttribute("y"));
			return Math.min(top + Number(bar.getAttribute("height")), 100) - top;
		});

	const readMarkedDays = () =>
		Array.from(element.querySelectorAll("svg g:first-of-type rect"), (mark) =>
			Number(mark.getAttribute("x")),
		);

	const readSelected = () =>
		element.querySelector("p:has(strong)")?.textContent;

	const readAxis = () =>
		Array.from(element.querySelectorAll("span"), (label) => label.textContent);

	const findSlider = () => element.querySelector("input");

	function point(type: string, clientX: number): void {
		const drawing = element.querySelector("svg");
		if (!drawing) {
			throw new Error("There is no drawing");
		}
		vi.spyOn(drawing, "getBoundingClientRect").mockReturnValue(
			new DOMRect(100, 0, 400, 200),
		);
		drawing.dispatchEvent(new MouseEvent(type, { clientX }));
		chart.detectChanges();
	}

	it("draws one bar per day in proportion to the highest value, also for days without usage", () => {
		show([500, 0, 2000, 1000]);

		expect(readHeights()).toEqual([25, 0, 100, 50]);
		expect(element.textContent).toContain("Höchster Tageswert 2.000");
		expect(readAxis()).toEqual(["01.03.2026", "04.03.2026"]);
		expect(element.querySelector("svg")?.getAttribute("aria-label")).toBe(
			"Antworten je Tag, höchster Tageswert 2.000",
		);
	});

	it("draws a visible bar for a day with little usage next to a day with much more", () => {
		show([1_000_000, 3, 0]);

		expect(readHeights()).toEqual([100, 1, 0]);
	});

	it("draws no bar when every value is zero", () => {
		show([0, 0]);

		expect(readHeights()).toEqual([0, 0]);
		expect(element.textContent).toContain("Höchster Tageswert 0");
	});

	it("marks days whose value is unknown or incomplete and draws no bar for an unknown one", () => {
		show([10, null, [5], 0]);

		expect(readMarkedDays()).toEqual([1, 2]);
		expect(readHeights()).toEqual([100, 0, 50, 0]);
		expect(element.textContent).toContain("Höchster Tageswert 10*");
		expect(element.textContent).toContain("Tage mit unvollständigem Wert");
	});

	it("does not call 0 the highest value next to an unknown one", () => {
		show([0, null]);

		expect(element.textContent).toContain("Höchster Tageswert unbekannt*");
		expect(readSelected()).toBe("Antworten am 02.03.2026: unbekannt*");
	});

	it("marks nothing when every value is complete", () => {
		show([10, 0]);

		expect(readMarkedDays()).toEqual([]);
		expect(element.textContent).not.toContain("unvollständig");
	});

	it("names a single day once and has nothing to select", () => {
		show([3]);

		expect(readHeights()).toEqual([100]);
		expect(readAxis()).toEqual(["01.03.2026"]);
		expect(readSelected()).toBe("Antworten am 01.03.2026: 3");
		expect(findSlider()).toBeNull();
	});

	it.each([
		["pointermove", 100, "01.03.2026: 1.500"],
		["pointermove", 299, "02.03.2026: 0"],
		["pointerdown", 300, "03.03.2026: 7"],
		["pointermove", 90, "01.03.2026: 1.500"],
		["pointermove", 510, "04.03.2026: 2"],
	])("names the value under the pointer: %s at %i", (type, clientX, value) => {
		show([1500, 0, 7, 2]);
		point(type, clientX);

		expect(readSelected()).toBe(`Antworten am ${value}`);
	});

	it("names the last day until the person selects another with the keyboard, then keeps it for other values", () => {
		show([1500, 0, 7]);

		expect(readSelected()).toBe("Antworten am 03.03.2026: 7");
		expect(findSlider()?.value).toBe("2");

		const slider = findSlider();
		if (slider) {
			slider.value = "0";
			slider.dispatchEvent(new Event("input"));
		}
		chart.detectChanges();

		expect(slider?.getAttribute("aria-valuetext")).toBe("01.03.2026: 1.500");

		show([30, 20, 10], "Input-Tokens");

		expect(readSelected()).toBe("Input-Tokens am 01.03.2026: 30");
	});
});
