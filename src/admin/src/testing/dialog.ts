/** jsdom knows the element but none of its methods. */
export function provideDialogMethods(): void {
	Object.assign(HTMLDialogElement.prototype, {
		showModal(this: HTMLDialogElement) {
			this.open = true;
		},
		close(this: HTMLDialogElement, returnValue?: string) {
			this.returnValue = returnValue ?? this.returnValue;
			this.open = false;
			this.dispatchEvent(new Event("close"));
		},
	});
}
