import { Component } from "@angular/core";
import { RouterOutlet } from "@angular/router";
import { AccountSearchStore } from "../account-search-store";

@Component({
	imports: [RouterOutlet],
	// Here, so term and hits stay while a person looks at an account. The injector of a route would keep them beyond the session
	providers: [AccountSearchStore],
	selector: "app-credit-corrections",
	templateUrl: "./credit-corrections.html",
})
export class CreditCorrections {}
