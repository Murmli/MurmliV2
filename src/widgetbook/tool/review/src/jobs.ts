import {
	type Device,
	languages,
	noneViewport,
	phoneDevices,
	themes,
} from "./devices.ts";
import type { UseCase } from "./enumeration.ts";
import { groupOf } from "./groups.ts";
import type { CaptureTarget } from "./route.ts";

export function captureJobs(useCases: readonly UseCase[]): CaptureTarget[] {
	const devices: readonly Device[] = [...phoneDevices, noneViewport];
	return devices.flatMap((device) =>
		useCases
			.filter(
				(useCase) =>
					device !== noneViewport || groupOf(useCase.path) === "foundations",
			)
			.flatMap((useCase) =>
				themes.flatMap((theme) =>
					languages.map((language) => ({
						path: useCase.path,
						device,
						theme,
						language,
					})),
				),
			),
	);
}
