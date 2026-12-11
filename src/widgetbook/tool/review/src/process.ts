import { spawn } from "node:child_process";

const failureOutputLines = 40;

export function runCommand(
	command: string,
	args: readonly string[],
	options: { cwd: string; env?: Record<string, string> },
): Promise<string> {
	return new Promise((resolve, reject) => {
		const child = spawn(command, args, {
			cwd: options.cwd,
			env: { ...process.env, ...options.env },
			shell: false,
			windowsHide: true,
		});
		let standardOutput = "";
		let combinedOutput = "";
		child.stdout.setEncoding("utf8");
		child.stderr.setEncoding("utf8");
		child.stdout.on("data", (chunk: string) => {
			standardOutput += chunk;
			combinedOutput += chunk;
		});
		child.stderr.on("data", (chunk: string) => {
			combinedOutput += chunk;
		});
		child.on("error", reject);
		child.on("close", (code, signal) => {
			if (code === 0) {
				resolve(standardOutput);
				return;
			}
			const tail = combinedOutput
				.trimEnd()
				.split(/\r?\n/)
				.slice(-failureOutputLines)
				.join("\n");
			reject(
				new Error(
					`${[command, ...args].join(" ")} failed with exit code ${code ?? signal}\n${tail}`,
				),
			);
		});
	});
}
