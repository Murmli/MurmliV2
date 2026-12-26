import { httpResource } from "@angular/common/http";
import { inject, linkedSignal } from "@angular/core";
import {
	patchState,
	signalStore,
	withComputed,
	withLinkedState,
	withMethods,
	withProps,
} from "@ngrx/signals";
import { CONFIGURATION } from "../configuration";
import { Session } from "./session";

export const AdminAccess = signalStore(
	{ providedIn: "root" },
	withProps(() => ({
		_session: inject(Session),
		_url: `${inject(CONFIGURATION).apiOrigin}/v1/admin/access`,
	})),
	withProps(({ _session, _url }) => ({
		_check: httpResource(() =>
			_session.state().status === "signed-in" ? _url : undefined,
		),
	})),
	withLinkedState(({ _session }) => ({
		_isMissing: linkedSignal({
			source: _session.state,
			computation: () => false,
		}),
	})),
	withComputed(({ _check, _isMissing }) => ({
		state: () => {
			if (_isMissing()) {
				return "missing";
			}
			switch (_check.status()) {
				case "resolved":
					return "granted";
				case "error":
					return "unavailable";
				default:
					return "checking";
			}
		},
	})),
	withMethods((store) => ({
		markMissing: () => patchState(store, { _isMissing: true }),
	})),
);
