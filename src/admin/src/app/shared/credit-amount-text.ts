const signedAmountFormat = new Intl.NumberFormat("de-DE", {
	signDisplay: "exceptZero",
});

export function describeSignedAmount(amount: number): string {
	return signedAmountFormat.format(amount);
}
