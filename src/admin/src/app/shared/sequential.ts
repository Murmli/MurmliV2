/** Runs the calls one after the other, so a late answer never brings back an older state. The operation must not fail. */
export function sequential<Arguments extends unknown[], Result>(
	operation: (...parameters: Arguments) => Promise<Result>,
): (...parameters: Arguments) => Promise<Result> {
	let last: Promise<unknown> = Promise.resolve();
	return (...parameters) => {
		const next = last.then(() => operation(...parameters));
		last = next;
		return next;
	};
}
