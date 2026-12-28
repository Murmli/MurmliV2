export const locales = ["de", "en"] as const;

export type Locale = (typeof locales)[number];

interface Texts {
	languageName: string;
	startHeading: string;
	startLink: string;
	inviteTitle: string;
	inviteHeading: string;
	inviteBody: string;
	inviteFallback: string;
	inviteTesters: string;
	notFoundHeading: string;
	notFoundLink: string;
}

export const texts: Record<Locale, Texts> = {
	de: {
		languageName: "Deutsch",
		startHeading: "Hier entsteht Murmli Version 2.",
		startLink: "Hier findest Du Version 1",
		inviteTitle: "Einladung zu Murmli",
		inviteHeading: "Du wurdest zu einer Liste in Murmli eingeladen.",
		inviteBody:
			"Öffne diesen Link auf einem Smartphone, auf dem Murmli installiert ist. Dann öffnet sich die Einladung in der App.",
		inviteFallback:
			"Die App öffnet sich nicht? Kopiere den Link aus der Nachricht und füge ihn in Murmli unter „Liste beitreten“ ein.",
		inviteTesters:
			"Murmli Version 2 ist noch im Test. Wer mittestet, bekommt die App über TestFlight (iOS) oder den internen Test von Google Play (Android).",
		notFoundHeading: "Diese Seite gibt es nicht.",
		notFoundLink: "Zur Startseite",
	},
	en: {
		languageName: "English",
		startHeading: "Murmli version 2 is being built here.",
		startLink: "Find version 1 here",
		inviteTitle: "Invitation to Murmli",
		inviteHeading: "You have been invited to a list in Murmli.",
		inviteBody:
			"Open this link on a smartphone with Murmli installed. The invitation then opens in the app.",
		inviteFallback:
			"The app does not open? Copy the link from the message and paste it in Murmli under “Join a list”.",
		inviteTesters:
			"Murmli version 2 is still in testing. Testers get the app through TestFlight (iOS) or the internal test on Google Play (Android).",
		notFoundHeading: "This page does not exist.",
		notFoundLink: "Go to the start page",
	},
};
