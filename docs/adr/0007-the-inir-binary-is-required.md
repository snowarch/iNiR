# ADR-0007: The inir binary is required

ADR-0006 put the inir binary behind the bash launcher as an option: `setup` fetched it with `|| true`, and
everything still ran through `scripts/inir` without it. That kept bash in every call the shell made: more than a
hundred `Quickshell.shellPath("scripts/inir")` calls in the base and the families, most of them the shell asking
one of its own IPC handlers to do something, each a bash start, the binary, a `qs ipc call` process and a socket
round trip back into the same process.

The decision of 2026-11-28 establishes Go and Rust as the preferred owners for native operations. The binary is part of
iNiR, not an option on top of it. Since 2026-12-12 no operation has a second implementation in Bash:

- `scripts/inir` finds the binary and execs it. With none, or one older than the tree, setup's words (`update`,
  `doctor`, `install`...) go to `./setup` and any other command says to run `inir update`.
- `setup` asks, shows and orders the steps; the binary does them (`inir_native_cli` in `sdata/lib/native-cli.sh`).
  `inir_setup_cli` runs before any command: a machine with no binary gets the pinned one in its place, and an update
  from an older iNiR works with a copy under `~/.cache/inir/setup-cli` until it swaps the installed one with the base.
  No binary of this version and no download means nothing changes (exit 25).

- `setup install` and `setup update` fail when no binary that runs is there after the fetch (`require_inir_cli_binary`
  in `sdata/lib/cli-binary.sh`). A failed download keeps a copy that runs; with none, nothing changes and the
  update says why. A package ships its own and names it (`INIR_CLI`, `INIR_FETCH_CLI=0`): Nix does.
- `setup doctor` (bash, so it runs only when the binary does not) installs a missing binary or fails step 6.
- The launcher that starts the shell names the binary in its environment (`INIR_CLI`) and the tree's own launcher
  the binary hands unported commands back to (`INIR_BASH_LAUNCHER`). A dev nest does the same.
- The shell has one owner for its own commands, `ShellExec` (`modules/common/functions`), over one path,
  `Directories.inir`:
  - `ShellExec.ipc(target, fn, args)` runs an IpcHandler of this shell in process (qs-rs `Ipc.call`): no process
    and no socket. A standalone window (Settings, the welcome; `INIR_STANDALONE_WINDOW=1`) holds copies of some
    services and their handlers, so there, and on a runtime without `Ipc.call`, the binary makes the call as
    `inir ipc TARGET FN ARGS`, the form no command name (`settings`, `hub`) shadows.
  - `ShellExec.inir(args)` runs a command of the binary (`settings-window`, `hub`, `service`, `kill-dialog`).
  - A command line another program runs (swayidle, inir-accel's family switch) takes `Directories.inir`.
- `Directories.inir` falls back to `scripts/inir` only for a shell started without the launcher's environment,
  which then hands over to the binary as before.

Each operation has one owner, and a failure is its answer: nothing runs it a second time another way.

## Installation and repair ownership

The CLI's `internal/session` owns launcher copy/link topology, login PATH blocks, completions, desktop entries,
bundled-font links, accel hooks and obsolete Niri startup removal. Doctor uses assets from the installed payload,
including after a rollback with a newer checkout present. Setup and the existing helper entry points use the same
owner through `inir cli integration`. Personal profile
content, completion targets and unrelated font directories are retained.

The CLI's `internal/prebuilt` owns the scoped WebEngine add-on operation used by Doctor, `inir webengine` and
`inir cli runtime-addon`. The installed payload supplies the pins; a download mirror supplies locations, never a
new checksum or runtime generation. The active parent must match exactly. Download and archive validation finish
before publishing add-on files. Per-file atomic replacement, a recovery journal and a completion marker published
last support interrupted repair without moving the parent runtime directory or its running executable. Recovery
preserves concurrent foreign edits and retains the recovery copy when it cannot safely restore a file.

The CLI's `internal/prebuilt` also owns verified runtime bundle staging, publication and recovery; `internal/deps`
owns distro detection, package classification, manager invocation and third-party staging. These providers do not imply a published CLI pin upgrade.

The shell update service resolves its repository and installed generation through `inir cli update-context`.
Doctor and the update service share version-record validation and publication. A linked checkout is reconstructed
from its own VERSION and Git identity; a copied installation keeps its installed generation even when its source
checkout advances. A package-managed or unrelated test payload cannot overwrite another installation's metadata.
An already correct record stays untouched. 

Setup uses the same record publisher through `inir cli version-record`. It verifies the checkout identity for
source installs, retains package-owned metadata and unknown fields, refuses nonregular destinations, and
publishes each file atomically. The legacy text file remains for older readers; a failed write is an installation
failure, not success. Updates use their existing rollback path when either metadata write fails. Linked installs
do not write a redundant record into their source checkout.

`internal/installer` owns snapshot creation, listing and retention through `inir cli snapshot`. It reuses the
native Hub checkpoint and prebuilt link validation, copies the previous executable and profile files, and uses
rsync for directory payloads. An exclusive snapshot lease, private staging and a no-replacement rename prevent
partial snapshots from being published. Retention only removes recognized snapshots with matching metadata.
Complete schema-2 snapshots also use `inir cli snapshot-restore`. Preflight checks the saved version identity,
Hub checkpoint and registry baseline, runtime links, directory and file destinations, and the saved CLI before
stopping the shell through its existing launcher. The native owner reuses Hub and prebuilt transactions, rsync
for the directory payloads, guarded file replacement, and the session integration provider for generated launchers
and user units. It stages the old CLI with the same publication receipt and restores it last. Personal launchers,
units, drop-ins and linked runtime checkouts are protected. A complete native snapshot stays on this path if a
required member is lost, rather than falling through to the legacy reader. Older snapshot shapes and CLIs keep
their compatibility reader. Individual publications are guarded; this is not a single cross-layer atomic commit.

Setup delegates its restart postcondition to the native session owner through `inir cli restart-verify`.
Only a new systemd invocation's journal can prove configuration and family readiness, and the active
process is rechecked before accepting it. Explicit load failures retain their diagnostics; unavailable
supervisors, journals and timeouts are unconfirmed rather than evidence of a broken configuration.

The payload owner also publishes installed manifests and reconciles orphan files through
`inir cli runtime-maintenance`. Doctor and setup share the guarded manifest publisher; unchanged
records retain their identity. Cleanup verifies the complete manifest against the source policy,
does not traverse plugin links, and retains private files, optional assets and source directories.

The prebuilt provider also prepares the private CLI candidate and publishes it through `inir cli cli-stage`.
Its native stage records the installed and prepared identities; publication uses the same executable lock as
the downloader, verifies the previous bytes against the snapshot, and refuses changed or missing stage
records. A previously published CLI may still prepare the historical stage format before its replacement
can run. Unavailable downloads retain a runnable, unmodified previous candidate, never partially verified bytes.

An IPC call to a known handler on an identified live instance returns the actual runtime result. Only a confirmed
pre-dispatch readiness response may be retried, on that same instance. An operational or ambiguous delivery failure
does not run the Bash launcher a second time. Thumbnail batches that announced their native protocol follow the
same boundary: the failed batch completes its queue without launching another writer over its partial results.

Settings and the welcome opened with no shell running get their runtime and environment from the same native launch.

Status: accepted; replaces ADR-0006's "the binary is optional". ADR-0006's hand-over no longer exists.
