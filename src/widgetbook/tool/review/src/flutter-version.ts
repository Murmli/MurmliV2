export type FlutterVersion = {
	frameworkVersion: string;
	dartSdkVersion: string;
};

export function parseFlutterVersion(output: string): FlutterVersion {
	const start = output.search(/^\{/m);
	if (start < 0) {
		throw new Error("fvm flutter --version --machine printed no JSON object.");
	}
	return JSON.parse(output.slice(start)) as FlutterVersion;
}
