const entities: Record<string, string> = {
	"&": "&amp;",
	"<": "&lt;",
	">": "&gt;",
	'"': "&quot;",
	"'": "&#39;",
};

const runNamePattern =
	/^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}-[0-9]{2}-[0-9]{2}Z-[0-9a-f]{7}$/;

const captureFilePattern = /^[A-Za-z0-9()_.-]+\.png$/;

export function escapeHtml(text: string): string {
	return text.replace(/[&<>"']/g, (character) => entities[character]);
}

export function capturePath(
	currentRun: string,
	run: string,
	file: string,
): string | undefined {
	if (!captureFilePattern.test(file) || file.includes("..")) {
		return undefined;
	}
	const encodedFile = encodeURIComponent(file);
	if (run === currentRun) {
		return `captures/${encodedFile}`;
	}
	if (!runNamePattern.test(run)) {
		return undefined;
	}
	return `../${encodeURIComponent(run)}/captures/${encodedFile}`;
}
