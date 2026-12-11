type Worker<Item> = {
	work(item: Item): Promise<void>;
	close(): Promise<void>;
};

export async function runWorkers<Item>(
	items: readonly Item[],
	workerCount: number,
	createWorker: () => Promise<Worker<Item>>,
): Promise<void> {
	const failures: unknown[] = [];
	let nextIndex = 0;
	const run = async (): Promise<void> => {
		try {
			const worker = await createWorker();
			try {
				while (failures.length === 0 && nextIndex < items.length) {
					const item = items[nextIndex];
					nextIndex += 1;
					await worker.work(item);
				}
			} finally {
				await worker.close();
			}
		} catch (error) {
			failures.push(error);
		}
	};
	await Promise.all(
		Array.from({ length: Math.min(workerCount, items.length) }, run),
	);
	if (failures.length > 0) {
		throw failures[0];
	}
}
