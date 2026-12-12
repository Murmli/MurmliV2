import { type ChildProcess, spawn } from "node:child_process";
import { setTimeout as delay } from "node:timers/promises";

const failureOutputLines = 40;
const terminationTimeoutMilliseconds = 5000;
const children = new Set<ChildProcess>();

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
			detached: process.platform !== "win32",
		});
		children.add(child);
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
		child.on("error", (error) => {
			children.delete(child);
			reject(error);
		});
		child.on("close", (code, signal) => {
			children.delete(child);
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

export async function terminateChildren(): Promise<void> {
	await Promise.all([...children].map(terminate));
}

async function terminate(child: ChildProcess): Promise<void> {
	const { pid } = child;
	if (
		pid === undefined ||
		child.exitCode !== null ||
		child.signalCode !== null
	) {
		return;
	}
	const closed = new Promise<void>((resolve) => child.once("close", resolve));
	await killTree(pid);
	await Promise.race([closed, delay(terminationTimeoutMilliseconds)]);
}

async function killTree(pid: number): Promise<void> {
	if (process.platform === "win32") {
		await runCommand("taskkill", ["/pid", String(pid), "/T", "/F"], {
			cwd: process.cwd(),
		}).catch(() => undefined);
		return;
	}
	try {
		process.kill(-pid, "SIGTERM");
	} catch {
		// The process group is already gone.
	}
}
