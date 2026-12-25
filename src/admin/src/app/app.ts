import { NgOptimizedImage } from "@angular/common";
import { Component } from "@angular/core";
import { RouterLink, RouterOutlet } from "@angular/router";

@Component({
	imports: [NgOptimizedImage, RouterLink, RouterOutlet],
	selector: "app-root",
	templateUrl: "./app.html",
})
export class App {}
