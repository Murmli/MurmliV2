import { httpResource } from "@angular/common/http";
import { computed, effect, inject, untracked } from "@angular/core";
import { Router } from "@angular/router";
import { signalStore, withComputed, withHooks, withProps } from "@ngrx/signals";
import { CONFIGURATION } from "../configuration";
import { aiArea } from "./areas";

const pathsWithNotice = ["/", ...aiArea.pages.map(({ path }) => path)].filter(
	// That page tells more about the pause itself
	(path) => path !== "/ki-pause",
);

export const AiPauseNoticeStore = signalStore(
	withProps(() => {
		const url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/ai/pause`;
		const router = inject(Router);
		const path = computed(() => {
			router.lastSuccessfulNavigation();
			const page = router.routerState.snapshot.root.firstChild;
			return `/${page?.routeConfig?.path}`;
		});
		// A computed of its own: With path() in the request, each change between two of these pages would be a new one
		const hasNotice = computed(() => pathsWithNotice.includes(path()));
		return {
			_path: path,
			_pause: httpResource<{ readonly isPaused: boolean }>(() =>
				hasNotice() ? url : undefined,
			),
		};
	}),
	withComputed(({ _pause }) => ({
		isPaused: () => _pause.hasValue() && _pause.value().isPaused,
		hasFailed: () => _pause.error() !== undefined,
	})),
	withHooks({
		onInit: ({ _path, _pause }) => {
			effect(() => {
				_path();
				// Unlike a new request it keeps the notice in place. It does nothing while an older answer is still on its way
				untracked(() => _pause.reload());
			});
		},
	}),
);
