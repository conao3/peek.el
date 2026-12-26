# Stage 1 audit

Base `c919a2b7f8e10d3ac02e65683eb34ab7c495b83a`. Full review covers peek.el, peek-tests.el, Makefile, Cask, git-hooks/pre-commit. All four findings require independent verification. No deletion is proposed.

## P1 A failed split suppresses retries on the same result

peek.el:154-167 (bug)

The hook saves the window, line start and modification tick before preview succeeds. When both splits fail, restoring space leaves that key unchanged. The next hook skips the preview even though a manual preview succeeds.

Force both splits to signal for one hook call in the grep fixture. Restore split-window and run the hook again without moving. Emacs 30.1 leaves peek-window nil. Calling peek-error-noselect opens a.txt. Check layout recovery separately from missing-file prompt suppression.

## T1 The other-buffer checks cannot distinguish a global hook leak

peek-tests.el:76-79,143-147 (weak test)

with-temp-buffer leaves the grep window selected. Even a global copy of the hook exits at peek.el:156 before the counter sees a preview. The hook membership assertions at lines 139-141 independently cover global installation.

Display the temporary buffer in the selected window and inject the hook globally under unwind-protect. Verify that the counter detects the leak.

## T2 The split fixture describes an existing preview

peek-tests.el:102-110 (incorrect documentation)

split-window duplicates the results window. Enabling peek-mode installs a hook but no command loop runs before peek-error. The split case tests an existing layout, not reuse of a preview.

Inspect peek-window immediately before peek-error with split non-nil. The lifecycle fixture at lines 161-187 exercises actual reuse.

## T3 Navigation lookup appears twice

peek-tests.el:284-289 (duplicated logic)

The same command-remapping map and two command symbols appear on both sides of peek-mode -1. Both observations matter. Only the lookup expression is duplicated.

Any shared lookup must still execute twice and return the four values asserted at lines 297-298.

### P1 reproduction

Load `peek-tests.el` with `emacs -Q --batch -L . -l peek-tests.el` and evaluate the following form. The three values are the automatic window, manual result and manual window.

```elisp
(peek-tests--with-grep-buffer (peek-mode 1) (cl-letf (((symbol-function 'split-window) (lambda (&rest _) (error "no room")))) (run-hooks 'post-command-hook)) (run-hooks 'post-command-hook) (princ (list peek-window (peek-error-noselect) peek-window)))
```

## Categories without findings

- Unconditionally passing ERT tests
- Redundant wrappers
- Comments repeating code
- Dead legacy paths
- Fixed sleeps

All 13 tests have falsifiable expectations. The count and fixture helpers isolate advice and cleanup. The owner and dedication predicates deliberately differ for repurposed windows. No child-process waits occur.
