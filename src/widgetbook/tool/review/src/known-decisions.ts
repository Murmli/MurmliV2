export type KnownDecision = {
	id: string;
	decision: string;
	source: string;
	scope: string;
};

const rowPattern = /^\| (KD-[0-9]{2,}) \| (.+?) \| (.+?) \| (.+?) \|$/;

export function readKnownDecisions(markdown: string): KnownDecision[] {
	const decisions = markdown
		.split(/\r?\n/)
		.map((line) => rowPattern.exec(line))
		.filter((match) => match !== null)
		.map(([, id, decision, source, scope]) => ({
			id,
			decision,
			source,
			scope,
		}));
	if (decisions.length === 0) {
		throw new Error("The known decisions file has no KD rows.");
	}
	const duplicate = decisions.find(
		({ id }, index) =>
			decisions.findIndex((other) => other.id === id) !== index,
	);
	if (duplicate !== undefined) {
		throw new Error(
			`The known decisions file lists ${duplicate.id} more than once.`,
		);
	}
	return decisions;
}
