/** The address of a page that shows settings. */
export type SettingPage = "/credits-preise" | "/abo-teilen" | "/technik";

export interface SettingText {
	readonly page: SettingPage;
	/** The heading above the setting. Null only for a setting per product, its label is the heading. */
	readonly section: string | null;
	readonly label: string;
	readonly explanation?: string;
	readonly productId?: string;
	/** Only where a lower value destroys data. */
	readonly lowerWarning?: string;
}

const texts = new Map<string, Omit<SettingText, "productId">>([
	[
		"StartingCredits",
		{
			page: "/credits-preise",
			section: "Credits",
			label: "Startguthaben",
			explanation: "Credits, mit denen ein neues Konto beginnt.",
		},
	],
	[
		"RefineShoppingListItemPrice",
		{
			page: "/credits-preise",
			section: "Credits",
			label: "Preis für das Bereinigen",
			explanation:
				"Credits für das Bereinigen eines rohen Eintrags. Ein neuer Wert gilt für Aufträge, die danach starten.",
		},
	],
	[
		"RenewalTolerance",
		{
			page: "/technik",
			section: "Toleranzen",
			label: "Toleranz nach dem Abo-Ende",
			explanation:
				"Wie lange ein Abo nach seinem Ende aktiv bleibt, solange RevenueCat kein Ende meldet.",
			lowerWarning:
				"Der neue Wert ist kleiner: Gilt dadurch das Abo eines Zahlers als beendet, wird seine Abo-Teilung endgültig aufgelöst.",
		},
	],
	[
		"DepletionTolerance",
		{
			page: "/technik",
			section: "Toleranzen",
			label: "Toleranz nach dem Fall unter die Schwelle",
			explanation:
				"Wie lange die Auskunft, was ein Konto darf, beim bisherigen Grund bleibt, nachdem der Kontostand unter die Schwelle gefallen ist. Bei 0 wechselt sie sofort.",
		},
	],
	[
		"RevenueCatEventRetention",
		{
			page: "/technik",
			section: "RevenueCat",
			label: "Aufbewahrung der RevenueCat-Ereignisse",
			explanation:
				"Wie lange ein Ereignis von RevenueCat nach seinem Empfang gespeichert bleibt. Ein kleinerer Wert löscht ältere Ereignisse endgültig.",
			lowerWarning:
				"Der neue Wert ist kleiner: Ältere Ereignisse von RevenueCat werden dadurch endgültig gelöscht.",
		},
	],
	[
		"RevenueCatDeletionRetention",
		{
			page: "/technik",
			section: "RevenueCat",
			label: "Aufbewahrung der Löschvermerke für RevenueCat",
			explanation:
				"Wie lange ein Löschvermerk für RevenueCat nach dem letzten Löschen des Kunden bleibt. Für den Wert gilt eine Bedingung, die der Server nicht prüft, sie steht in Murmli/BackOffice#23. Ein kleinerer Wert löscht ältere Löschvermerke endgültig.",
			lowerWarning:
				"Der neue Wert ist kleiner: Ältere Löschvermerke für RevenueCat werden dadurch endgültig gelöscht.",
		},
	],
	[
		"SharedSubscriptionMaximumPersons",
		{
			page: "/abo-teilen",
			section: "Abo-Teilung",
			label: "Höchstzahl der Personen",
			explanation: "Wie viele Personen eine Abo-Teilung höchstens hat.",
		},
	],
	[
		"SharedSubscriptionInvitationLifetime",
		{
			page: "/abo-teilen",
			section: "Abo-Teilung",
			label: "Gültigkeit einer Einladung",
			explanation:
				"Wie lange eine Einladung in eine Abo-Teilung und das Angebot einer Liste darin gelten. Ein neuer Wert gilt für Einladungen und Angebote, die danach entstehen.",
		},
	],
	[
		"SharedSubscriptionJoinLifetime",
		{
			page: "/abo-teilen",
			section: "Abo-Teilung",
			label: "Wartezeit eines Beitritts",
			explanation:
				"Wie lange ein Beitritt zu einer Abo-Teilung auf den Zahler wartet. Ein neuer Wert gilt für Beitritte, die danach entstehen.",
		},
	],
	[
		"SubscriptionQuota",
		{
			page: "/credits-preise",
			section: null,
			label: "Kontingent",
			explanation:
				"Credits für einen bezahlten Zeitraum, je Produkt. Ein neuer Wert gilt ab dem nächsten Zeitraum, schon gebuchte Kontingente bleiben.",
		},
	],
	[
		"SubscriptionShareable",
		{
			page: "/abo-teilen",
			section: null,
			label: "Abo teilbar",
			explanation: "Ob sich ein Abo teilen lässt, je Produkt.",
		},
	],
]);

/** Tells the settings per product apart, which share their label. */
export function describeTitle({ label, productId }: SettingText): string {
	return productId ? `${label}, Produkt ${productId}` : label;
}

export function findSettingText(name: string): SettingText {
	const [group, ...productId] = name.split(".");
	const text = texts.get(group);
	return text
		? { ...text, productId: productId.join(".") }
		: { page: "/technik", section: "Weitere", label: name };
}
