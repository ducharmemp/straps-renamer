# Contributing to straps-renamer

This file holds the test commands for straps-renamer. Run them from the repository root.

## Run the tests

Run one spec, then every spec with a fresh Neovim per file, in the development shell:

```sh
nix develop --no-write-lock-file -c busted tests/title_spec.lua
nix develop --no-write-lock-file -c bash -c 'fail=0; for s in tests/*_spec.lua; do busted "$s" || fail=1; done; exit "$fail"'
```

`STRAPS_ROOT` names the Straps checkout the specs load; the devShell sets it to the flake input, and `../straps` is the fallback. The specs use fake `curl` binaries or mocked transport and never reach the network. The shared bootstrap isolates `XDG_CONFIG_HOME` before Straps setup, so saved credentials do not affect the tests.

## Verify the result

The loop exits 0 and each spec reports no failures.

Known issue: in a Git checkout with no `.jj` directory, such as a plain `git clone`, `tests/auth_spec.lua` fails 1 test ("reports provider resolver errors through rename's callback", line 489: expected 0, got 2), so the loop exits 1. When Straps finds `.git` and no `.jj` above the working directory, it runs `git rev-parse --abbrev-ref HEAD` and `git status --porcelain` through `vim.system` to describe the repository, and the spec's `vim.system` stub counts those two calls. The spec passes in a jj checkout and under `nix flake check --no-write-lock-file`, whose build copy has no `.git`.

The `tests-nightly` check runs the same tests on the Neovim nightly that `flake.lock` pins, on every system except `x86_64-darwin`. A weekly CI run uses the newest nightly.

## Documentation

Behavior changes go in `doc/straps-renamer.txt` in the same change. Change `README.md` only when the change alters the pitch, the requirements, the install steps, the quick start, the headline features or a data disclosure; the README holds no full option reference, limits or edge cases.
