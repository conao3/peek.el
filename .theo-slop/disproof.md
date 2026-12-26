# Stage 2 independent disproof

Reviewed `f39a4eeadbe02fe423bc3f1a562f869998b2f4d9` and all six Stage 1 files.

**3 survived, 1 disproved, 0 vetoed.** GNU Emacs 30.1, make test without Cask, 13 passed, 0 unexpected. Additional probes ran in batch with peek-tests.el loaded.

## P1 (survived) A failed split prevents recovery on the same result

`peek.el:80-102,154-167`

In the grep fixture, enable the mode and bind window-min-height and window-min-width to the selected window's full dimensions for one post-command hook. Both real splits fail. After restoring the limits, the next hook calls peek-error-noselect zero times and peek-window remains nil. A manual call opens a.txt immediately.

The hook records the location before display succeeds. Moving lines or toggling the mode bypasses the stale entry. Allow recovery specifically after a split failure when space returns. Preserve successful deduplication and prompt suppression. In the missing-file fixture two hooks produced one read-file-name attempt and no preview.

## T1 (survived) The hidden buffer masks a leaked hook

`peek-tests.el:76-79,139-147`

Injected the hook globally under unwind-protect, then repeated with a forwarding function. For both (1) and (1 -1), the existing helper counted 0 calls and displaying the temporary buffer counted 1. The guard at peek.el:156 skips a buffer outside the selected window.

The membership test catches direct installation, but the forwarding function still yielded the expected (t nil) and (nil nil). Display the temporary buffer during the behavioral check. Keep both membership assertions. No production leak was observed.

## T2 (survived) The fixture docstring claims a preview already exists

`peek-tests.el:102-110`

Before advice on peek-error in the split case observed two windows displaying the results buffer and nil peek-window. The helper returned (t 3). Enabling the mode installs the hook without running it.

Correct only the false precondition in the docstring. The fixture starts with split results and the mode enabled. The lifecycle test already checks preview reuse by identity.

## T3 (disproved) Both remapping observations are necessary

`peek-tests.el:280-289,297-298`

The helper returned (compilation-next-error compilation-previous-error nil nil). The two lookups sample different active keymaps on either side of disabling peek-mode.

Keep both observations. Sharing the short expression adds indirection without improving coverage or demonstrating a speedup.

## Performance and CI

Recomputing the ten paired log ratios in 10wh.md gives 1.064768x with a one-sided 95% lower bound of 0.972219x. Reject the guard rewrite under the 1.5x threshold.

The Makefile and make -n test confirm that only lint needs Cask in this workflow. The 31.1 job alone runs lint. Skipping setup in the other five jobs removes redundant work. The recorded 22 runner-seconds are a single-run estimate, not a verified wall-clock gain. All four action tags match actions.lock.

WORKFLOW_ACTIONS_LOCK_NEEDED: no

## Compatibility and scope

Counts cover the four audit IDs. No victim sleeps or cancellation waits were found. Preserve the peek feature and group, all four interactive commands and their return and selection behavior, peek-window-side, buffer-local peek-window and peek-mode, peek-mode-hook, peek-mode-map and both remappings. No external consumer changes are required.
