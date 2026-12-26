# CI execution time

One recommendation for `.github/workflows/test.yml`. Apply the lint condition `if: matrix.emacs_version == '31.1'` to `cask/setup-cask@v1.1.0`. Keep every test job. Only lint invokes Cask. Both `make -n test` and ten runs without Cask confirm the test path needs only Emacs and Make.

[Base run 51856772902](https://github.com/conao3/peek.el/actions/runs/51856772902) reports these Cask step durations from completed_at minus started_at, excluding queue wait.

| Emacs | 26.1 | 26.2 | 26.3 | 27.1 | 31.1 | snapshot |
|---|---:|---:|---:|---:|---:|---:|
| Seconds | 4 | 5 | 3 | 5 | 4 | 5 |

The five removable steps total **22 runner-seconds** per equivalent matrix. Parallel execution limits wall-clock savings. Keep the 4 seconds on 31.1. This estimate uses one run and excludes Python setup.

The six distinct versions each compile once. No Nix, Cargo, forced single-job build or explicit source build of CI tools appears. Only the lint job installs package dependencies. Its entire lint step takes 3 seconds, with no measured net cache benefit. PR concurrency cancellation and job timeouts are absent. They bound superseded or stalled work, with no savings assigned for a successful isolated run.

All four uses entries match release tags in actions.lock. Documentation only. WORKFLOW_ACTIONS_LOCK_NEEDED: no
