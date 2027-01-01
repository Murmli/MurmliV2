import { describeProvider } from "./ai-provider-text";

export interface AiModelChoice {
	readonly provider: string;
	/** The identifier the provider knows it by. */
	readonly model: string;
}

export function describeModel(choice: AiModelChoice | null): string {
	return choice === null
		? "kein Modell"
		: `${choice.model} (${describeProvider(choice.provider)})`;
}
