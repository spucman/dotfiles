# PR Proving Flow

Conductor procedure when a reviewer report contains a `#### PR proving request` block. Read this file only in that case.

1. Ask the user verbatim: "Download the PR code into `.tmp/` to prove findings by running repros? (a snapshot is NOT a sandbox: repros run with your user's permissions, home dir and network)". On no, present the report as is (findings stay UNPROVEN) and download nothing.
2. On yes, run the download commands from the block yourself, one at a time (each prompts under the global rules; the download writes via shell, not the edit tool). Guards:
   - `git check-ignore .tmp/review-pr-<N>/` printing nothing: warn that `.tmp/` is not ignored and ask whether to continue. Never edit `.gitignore`.
   - `git rev-parse FETCH_HEAD` must equal `headRefOid`, else abort: "PR changed during review".
   - Install no dependencies; a repro that needs them stays UNPROVEN ("deps absent in snapshot").
   - No local git repo of the project, or a host without a read-only download skill: skip proving with a note.
3. Re-dispatch `reviewer` with `snapshot: .tmp/review-pr-<N>/`, `head_sha`, the candidates, `Nitpick scope: prove (original scope: …)` and the line "User consented to executing repros in the snapshot: execution is permitted (every run is still `ask`)". It reads code from the snapshot, reports symlinks (`find .tmp/review-pr-<N> -type l`) and writes repros to `.tmp/review-proof/pr-<N>-<NN>-<slug>/`.
4. Offer "Delete `.tmp/review-pr-<N>/`? (kept PROVEN repros import from it)"; run `rm -rf .tmp/review-pr-<N>` only after the user confirms.
