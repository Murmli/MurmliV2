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
	withProps(() => ({ _router: inject(Router) })),
	withProps(({ _router }) => {
		const url = `${inject(CONFIGURATION).apiOrigin}/v1/admin/ai/pause`;
		const hasNotice = computed(() => {
			_router.lastSuccessfulNavigation();
			const page = _router.routerState.snapshot.root.firstChild;
			return pathsWithNotice.includes(`/${page?.routeConfig?.path}`);
		});
		return {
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
		onInit: ({ _router, _pause }) => {
			effect(() => {
				_router.lastSuccessfulNavigation();
				// Unlike a new request it keeps the notice in place. It does nothing while an older answer is still on its way
				untracked(() => _pause.reload());
			});
		},
	}),
);
