# BiSafeLink (BSL) / 双链

**One line:** a bidirectional safe-link plugin for Godot 4 GDExtension. A reference is a plain
`Node` member (zero wrapper, zero per-frame lookup). It supports two modes: explicit links
(`slink` + `sdel`) and automatic links (`alink`) that invalidate owner members when the engine
natively destroys a linked node, without changing the project's deletion pipeline.

Documentation is provided in exactly two files:

- English: this file (`README.md`)
- Chinese: [`README.zh-CN.md`](README.zh-CN.md)

Both files are also copied into `addons/bsl/` so they travel with the distributed plugin folder.
There is no editor setting and no runtime language switch.

---

## 1. What this plugin deliberately does and does not do

- The hot path is a native Godot member access, e.g. `if a != null and a is HP: a.hp -= 10`.
  BSL does not wrap the target and does not look anything up on access.
- Two link modes are tracked: **explicit** (`slink`) and **automatic** (`alink`). Plain assignment
  is never intercepted.
- Explicit links are cleared synchronously by `sdel()` **only when the target is deleted through
  `sdel()`**. Native `queue_free()`, `free()`, scene unloading or removing a node from the tree
  bypasses the explicit contract and is not repaired by the plugin.
- Automatic links (`alink`) use a GDExtension instance-binding destruction callback. When the
  engine really destroys a linked target or owner, auto links are cleaned up automatically; no
  `sdel()` call is needed. This is not a tree event: `remove_child()` or reparenting a live node
  does **not** clear an auto link.
- Neither mode connects to `tree_exiting` / `tree_exited` or polls every frame. No GC is used.
  Explicit mode does not install any destruction hook; auto mode installs one instance binding per
  participating node.
- No global reachability scan. No locking. Not thread-safe.
- Only direct **member variables** are guaranteed. Locals, arrays, dictionaries and nested object
  graphs are not traversed.
- This version exposes six functions and no base classes, aliases or `ulink` helper.

---

## 2. Public API (six functions)

All six are static methods on the native class `BSL`:

```gdscript
BSL.slink(owner: Node, target: Node, member_name: StringName = &"") -> Node   # explicit
BSL.alink(owner: Node, target: Node, member_name: StringName = &"") -> Node   # automatic
BSL.sdel(node: Node) -> void
BSL.is_slink(node: Node) -> bool   # explicit or automatic participation
BSL.is_alink(node: Node) -> bool   # automatic participation only
BSL.flush_sdel() -> void
```

The extra query interfaces are exposed because mixed projects need to distinguish auto links from
explicit links: `is_slink()` is the general "is this node part of any link" check, while
`is_alink()` answers the narrower auto-mode question. Both are O(1) and have no side effects.

### Why `BSL.slink(...)` and not a bare global `slink(...)`?

GDScript global-scope functions are built-in Godot utility functions. A GDExtension cannot register
new ones. In the godot-cpp version used by this workspace (extension API 4.5.0),
`ClassDB::bind_static_method("@GlobalScope", ...)` fails with
`Class '@GlobalScope' doesn't exist.` because godot-cpp looks the class up in its own extension
class table. The fallback required by the original design is therefore the **primary** entry point
here: static methods on `BSL`.

No GDScript autoload or script shim is required.

### In-editor class reference (XML docs)

The Godot editor's integrated class reference is generated from
`doc_classes/BSL.xml`, which is compiled into the debug/editor DLL through
`GodotCPPDocData` (release template builds omit it). After rebuilding the plugin and restarting
the editor, open Godot's help (F1) and search for `BSL`, or Ctrl+Click the class name in a script.

The XML class reference is Chinese, matching the surrounding project's `doc_classes` files.
GDExtension class documentation has one XML per class and no per-plugin language switch, so the
English documentation remains `README.md` (and this file). To show English text in the editor help,
replace the XML content and rebuild. If the docs do not appear, check that the DLL in use was
rebuilt with `target=template_debug`/`editor`, not only `template_release`, and restart the editor.

### `slink(owner, target, member_name = "")`

- Returns `target` itself on success (the exact native `Node`, not a wrapper).
- `owner` is the node that holds the member; `target` is the node being referenced.
- Two arguments (`member_name` empty): scan mode. The first scan link for an `owner` caches its
  direct script member names (`PROPERTY_USAGE_SCRIPT_VARIABLE`). On deletion, BSL iterates that
  cache and clears members whose current value is still the target.
- Three arguments: explicit mode. On deletion, BSL only checks and clears the named member; O(1)
  per link. Linking the same `(owner, member)` to a new target replaces the previous registration
  for that member.
- Before clearing in either mode, BSL checks the current value again. If `a` was reassigned to a
  new target, deleting the old target does **not** clear `a`.
- Returns `null` and does nothing when `owner` or `target` is `null`/invalid, or when either node
  is already pending deletion (`sdel` called) or queued for deletion.
- The call style `a = BSL.slink(self, target, "a")` is safe: `slink()` runs before the assignment,
  so BSL must not require the member to already equal `target` at link time.

### `alink(owner, target, member_name = "")`

- Same arguments, return value and scan/explicit member rules as `slink()`, but creates an
  **automatic** link instead of an explicit one.
- When the target is destroyed by the engine (`queue_free()`, `free()`, scene teardown, etc.), every
  tracked owner member is cleared with the same value check; no `sdel()` call is needed.
- When the owner is destroyed by the engine, its auto outgoing registrations are removed from the
  target tables.
- `remove_child()` and reparenting a live node do **not** clear auto links; only real object
  destruction does. This makes auto mode a good fit for UI references and pooled/live objects.
- A live target in the delete buffer or already queued for deletion is rejected just like in
  `slink()`. A duplicate `(owner, target, member)` auto link returns the target without creating
  another entry.
- Auto mode attaches one GDExtension instance binding to each participating owner/target (small
  extra memory per node). It does not add nodes, connect tree signals, or poll.
- Mixing modes on the same member is allowed, but only same-mode explicit member registrations are
  replaced when relinking. Registrations in the other mode can remain until the old target is
  destroyed; the value guard still prevents a wrong clear.
- **See the auto-mode risks in section 4 before using it as a base-layer contract.**

### `sdel(node)`

1. Clears all incoming links (explicit and automatic): every tracked owner member pointing at
   `node` is set to `null` synchronously (with the value check).
2. Removes `node`'s own outgoing registrations from every target table (both modes).
3. Clears the node's scan cache.
4. Appends `node`'s `ObjectID` to the delete buffer, then automatically flushes the buffer to
   `queue_free()` when the outermost `sdel()` call finishes.

`sdel(null)` is a no-op. `sdel()` on a valid node with no links is allowed; it still queues the node
for deletion with `queue_free()` (safe delete is the deletion entry, not only a bookkeeping
function). Repeated `sdel()` is ignored or harmless. No manual `flush_sdel()` call is required;
`queue_free()` itself defers the actual release to the end of the frame. Auto links do not require
`sdel()`; it is provided for explicit links and mixed projects.

### `is_slink(node)`

Returns `true` when `node` participates in any tracked link: an explicit or automatic owner with
outgoing links, a target with incoming links, or a node currently inside an `sdel()`/auto-cleanup
pass. Returns `false` for `null`/invalid nodes and for nodes with no registration. After cleanup
finishes, the node's links are gone and this returns `false`. This is an O(1) table lookup; it does
not modify links and never creates a node.

For explicit links, use it when a node decides how to delete itself:

```gdscript
if BSL.is_slink(self):
    BSL.sdel(self)
else:
    queue_free()
```

Auto-linked nodes do not need this branch: native `queue_free()` is enough. Do not check only
incoming links for explicit mode: an owner that merely references another node must still take the
`sdel` branch, otherwise its outgoing registrations would be left behind.

### `is_alink(node)`

Returns `true` only when `node` participates in an automatic link (`alink`) as owner or target, or is
currently being cleaned up by the auto destruction callback. Returns `false` for explicit-only nodes,
null/invalid nodes and unregistered nodes. O(1), no side effects.

### `flush_sdel()`

Optional compatibility entry that hands every buffered `ObjectID` that still resolves to a `Node`
to `queue_free()`. `sdel()` already auto-flushes at the end of its outermost call, so this is
normally a safe no-op and does not need to be called by scripts. Auto-link destruction cleanup does
not use this buffer. Actual destruction always happens at the end of the current frame (or at the
engine's normal deferred-free point), because it uses `queue_free()`. Therefore:

- Member nulling is synchronous at `sdel()`.
- Memory release is delayed until the engine's deferred free, even after `sdel()` auto-flushes.
- `is_instance_valid(node)` may still be `true` during the frame in which `sdel()` ran.
- No per-frame callback or GDScript-side flush loop is used.
- Calling `flush_sdel()` from inside a setter invoked by `sdel()` is deferred until the current
  clear pass and queued deletions finish.

---

## 3. Two-argument vs three-argument mode

| | Two arguments (`member_name` empty) | Three arguments (`member_name` non-empty) |
|---|---|---|
| Purpose | Convenience: clear every direct script member that still points at the target | Precision / low deletion cost |
| Link-time cost | First link per owner scans `get_property_list()` once and caches names; later links O(1) average | O(1) average table operation; no property scan |
| Delete-time cost | O(incoming links × cached members of that owner) | O(incoming links), one property get/set each |
| Finds | Direct GDScript script variables only | Exactly the named member/property |
| Untyped GDScript `var a` | Supported (NIL-typed candidates are cached) | Supported if the name is correct |
| C++ plain member fields | Not visible | Use a property exposed via `ADD_PROPERTY` and its setter |
| Value guard | Yes, before clearing | Yes, before clearing |
| Relinking the same member to a new target | A scan link for the old target remains until the old target is deleted; the value guard prevents a wrong clear | The old explicit registration of `(owner, member)` is removed and replaced |

The two modes are independent: an owner can have both kinds of entries for the same target. There
is no deep recursion and no inspection of arrays or dictionaries.

---

## 4. Ownership, lifecycle and contracts

**Explicit mode: both sides must use `sdel()`.** The contract is caller-driven and has no
destruction hook.

- **Target dies first (explicit):** `BSL.sdel(target)` clears owner members, removes target's own
  edges, and automatically queues the target with `queue_free()`.
- **Owner dies first (explicit):** `BSL.sdel(owner)` removes the owner's outgoing registrations and
  clears links pointing at the owner. A later target deletion does not crash.
- **Native deletion of an explicit owner:** the reverse table stores only `ObjectID`. During a
  later `sdel(target)`, `ObjectDB::get_instance()` is checked; a dead owner's entries are discarded
  without touching a wild pointer.
- **Native deletion of an explicit target:** BSL gets no notification, so the member is not cleared
  and the table entry is not automatically swept. The member behaves like Godot's normal
  freed-object reference and the stale `ObjectID` key is harmless (it never resolves to a new
  object). It only costs memory until some later clean-up or process exit.
- **Repeated `sdel()` / null / unregistered node:** handled idempotently as described above.
- **Re-entrancy:** clearing calls `Object.set()`, which may run a GDScript setter that calls
  `slink()`, `alink()`, `sdel()` or `flush_sdel()`. Tables are snapshotted before user code runs;
  nested `sdel()` calls are queued; nested `flush_sdel()` is deferred. Clearing never iterates a
  live container while user code can mutate it.
- **Property setters:** if a member has a custom setter, clearing it runs that setter. BSL checks
  the return value only implicitly; a setter that rejects `null` can prevent the clear.
- **Owner's script changes or loses the property:** the cached names are for the owner's script at
  the first scan link. Missing properties simply fail the value check/set. Re-link after changing a
  script.
- **No tree events:** removing and re-adding a node (reparenting) does not delete it; `sdel()` is
  the explicit delete call and must not be put in `tree_exited` as a generic cleanup.
- **Not thread-safe:** timing and thread confinement belong to the caller.

**Automatic mode: no `sdel()` is required.** `alink()` attaches a GDExtension instance binding to
each participating owner and target. When the engine actually destroys either object, its free
callback removes the auto-link registrations and clears surviving owner members with the same value
check. Only auto links are auto-cleaned; explicit links still follow the explicit contract above.

### Auto-mode risks and limits

- **Cleanup runs inside a native destruction callback.** Clearing a member calls `Object.set()`,
  which may run a GDScript setter at destruction time. This is the highest-risk area: test custom
  setters, owner/target destroyed in the same frame, scene tree teardown and UI teardown on the
  actual Godot version (4.8 in this project).
- **Same-frame owner + target destruction is best-effort.** BSL skips owners already marked as
  dying, but if a child callback reaches a parent that is mid-destruction and not yet marked, a
  setter could observe teardown-time state. Do not rely on member-clearing side effects during bulk
  teardown.
- **Engine API dependency.** The GDExtension instance-binding API exists in the 4.5+ API compiled
  here, but its teardown behavior must be verified on the target engine version; this README does
  not claim benchmark or teardown-test results.
- **Plugin unload with live objects.** Auto mode keeps native callbacks attached to linked nodes.
  If the extension library is unloaded while linked objects still live, a later free callback would
  point into unloaded code. This plugin uses `reloadable = false`; do not keep live auto links
  across plugin unload/shutdown. Normal scene teardown before extension shutdown is expected to be
  safe, but verify it in the host project.
- **Leaving the tree is not destruction.** `remove_child()` and reparenting do not clear auto
  links. Only real object destruction does; a node removed and later freed still gets its binding
  callback at actual free time.
- **Mixing explicit and auto mode on one member.** Relinking replaces registrations in the same
  mode only. An old-mode registration can remain until that old target is destroyed; the value
  guard prevents clearing the new target, but bookkeeping is not fully cross-mode-replaced.
- **No per-frame overhead, but more link-time state.** Auto mode adds one native binding per
  participating node and a second pair of tables. Public arrays/dictionaries/locals remain
  untracked, and auto mode is not thread-safe or cross-process.

---

## 5. Performance notes and measured test report

Hardware details, raw logs, measured results and known limits for this project's test runs are in
[`docs/performance-test-report.md`](docs/performance-test-report.md). The notes below describe the
cost model; the report records what was actually observed on the test machine.



- Member read/write: zero plugin overhead; the member is a native `Node` reference.
- Nodes that never use BSL: zero overhead; no callbacks, no polling, no per-node registration.
- `slink` (explicit): average O(1) hash/vector work plus a small dedupe scan of the owner's
  outgoing list. The owner index also avoids scanning every target table when an owner is deleted.
- `slink` (scan, first time per owner): one `get_property_list()` pass and cache; this allocates
  property dictionaries. For spawn-heavy paths, prefer explicit mode or reuse owners.
- `sdel` (scan): cost grows with incoming links × cached member count. Deleting a target referenced
  by thousands of scan-mode owners in one frame can produce a visible spike. Use explicit mode for
  high-fan-in relations.
- `sdel` (owner-first) removes entries from target vectors; Vector removal is linear in the
  target's incoming degree. Typical degrees are small; only very high fan-in plus deleting owners
  one by one can approach quadratic cumulative cost. The simple vector layout was kept on purpose;
  only optimize after profiling.
- `alink` (auto): same table/link cost as `slink`, plus at most one GDExtension instance binding per
  participating owner/target. Destruction cleanup is driven by the native free callback, not by a
  frame loop; there is no polling cost per frame. Auto mode adds a second pair of link tables.
- `sdel` also synchronously drains auto-link entries when both modes are mixed.
- `flush_sdel`: O(buffer size), plus the engine's own deferred deletion cost.
- Memory per link: one `BSLEntry` on the target side plus one `BSLOutEntry` on the owner side;
  roughly tens of bytes excluding hash overhead. Scan caches store `StringName`s. Auto-mode
  bindings add a small allocation per participating node, not per link.
- Do not relink every frame: `slink()`/`alink()`/`sdel()` are not meant to be per-frame operations.
  The zero-cost promise applies to member reads, not to link churn.

---

## 6. What is not tracked (hard boundary)

- Local variables inside functions.
- Elements of `Array`, `Dictionary`, `Packed*Array`, resources or nested objects.
- A member that is reassigned without calling `slink()` or `alink()` again.
- Values held only behind a getter or computed on demand.
- Plain C++ member fields of a native class (they are not properties; expose a property and use
  three-argument mode if you need this).
- Reference-counted resources (`Resource`) are not the target type; both link functions accept
  `Node` only.
- Cross-process / multiplayer references. BSL is a local process memory-lifetime mechanism only.
- Tree membership changes: auto links survive `remove_child()`/reparenting and are cleared only on
  actual object destruction.

---

## 7. Build and install

### Target version

- Built against the godot-cpp in this workspace, whose extension API reports **4.5.0 stable**
  (Godot 4.5 API, C++17, `godot-cpp` 4.5 branch baseline).
- Intended engine: **Godot 4.5 or newer**; the surrounding workspace runtime is Godot
  **4.8-dev6**. The plugin uses only long-standing GDExtension APIs.
- `.gdextension` declares `compatibility_minimum = "4.5"`. To support Godot 4.3/4.4, check out
  the matching `godot-cpp` branch, rebuild, and lower the value only after verifying that branch's
  generated interface works with the engine you target.
- No binaries are included. Nothing in this repository has been compiled or tested here; the user
  builds and tests.

### Repository layout

```text
BiSafeLink/
├── .gdignore                 # keeps the surrounding Godot project from scanning this repo
├── SConstruct                # standalone build script
├── src/
│   ├── register_types.h/.cpp
│   └── bsl/
│       ├── bsl_types.h
│       ├── bsl_manager.h/.cpp
│       └── bsl_globals.h/.cpp
├── addons/bsl/
│   ├── bsl.gdextension
│   └── tests/
│       ├── bsl_test.gd
│       ├── bsl_test_owner.gd
│       └── bsl_test.tscn
├── README.md                 # this file
└── README.zh-CN.md           # 中文文档
```

### Build

`SConstruct` searches for `godot-cpp` in this order: the `GODOT_CPP_PATH` environment variable,
`./godot-cpp` (next to this `SConstruct`), then `../godot-cpp` (a sibling of this repository). In
this workspace the sibling already exists.

On Windows with MSVC, `SConstruct` sets `TEMPFILEENCODING` to the system ANSI code page before
godot-cpp is loaded. SCons 4.11 otherwise writes long-command response files as UTF-8 without a
BOM; MSVC's `cl.exe`/`link.exe`/`lib.exe` expect ANSI, UTF-16, or UTF-8 with a BOM, so a Chinese
workspace path can produce a garbled path and `LNK1104`. The path handed to `SConscript` is also
kept relative whenever possible. If you still hit this error, build from an ASCII-only path or map
the workspace to an ASCII drive letter (for example `subst X: "D:\..."` and build from `X:`).

```powershell
# from the BiSafeLink directory, Windows
$env:GODOT_CPP_PATH = "..\godot-cpp"
python -m SCons platform=windows target=template_debug
python -m SCons platform=windows target=template_release
```

```bash
# Linux
export GODOT_CPP_PATH=../godot-cpp
scons platform=linux target=template_debug
scons platform=linux target=template_release

# Android (requires NDK; same flags as the surrounding project)
python -m SCons platform=android arch=arm64 target=template_debug
python -m SCons platform=android arch=arm64 target=template_release
```

Use `target=template_debug` / `target=template_release`; the `.gdextension` entries are written for
those filenames. Do not use `target=editor` unless you add matching library entries yourself.

On Windows, `编译.bat` in the plugin root runs four builds in sequence: Windows `template_debug`,
Windows `template_release`, Android arm64 `template_debug`, and Android arm64 `template_release`.
It follows the same command pattern as the enclosing project's `编译.bat`. The Android libraries
are built by SCons with the Android NDK; the JDK used for APK/Gradle packaging is not involved in
the GDExtension `.so` build, so make sure the same Android SDK/NDK environment as the enclosing
project is available. Linux libraries must be built on a Linux host (or with a working cross
toolchain); the `.gdextension` already contains the matching Linux paths.

Outputs (created by the build, not committed):

| Platform | Output under `addons/bsl/bin/` |
|---|---|
| Windows x86_64 debug | `windows/bsl.windows.template_debug.x86_64.dll` |
| Windows x86_64 release | `windows/bsl.windows.template_release.x86_64.dll` |
| Linux x86_64 debug | `linux/libbsl.linux.template_debug.x86_64.so` |
| Linux x86_64 release | `linux/libbsl.linux.template_release.x86_64.so` |
| Android arm64 debug | `android/libbsl.android.template_debug.arm64.so` |
| Android arm64 release | `android/libbsl.android.template_release.arm64.so` |

`bsl.gdextension` contains matching entries for these six variants (Windows, Linux, Android). Add
entries for other platforms only after you have produced and verified those binaries.

### Install into another Godot project

1. Copy this repository's `addons/bsl/` directory into the other project's `addons/bsl/`.
   Do not copy `.gdignore` (it belongs to this repo's enclosing project only).
2. Build the libraries for the target platform, or copy prebuilt files into
   `addons/bsl/bin/<platform>/` using the names above.
3. Restart the Godot editor so ClassDB and GDExtension registration are reloaded.
4. `reloadable = false`: rebuilding while the editor is open does not hot-reload; restart the
   editor. State is intentionally not persisted across DLL reloads because the link tables are
   process-local C++ memory.

The plugin does not touch the enclosing multiplayer project's `src/`, `场景/`, or existing
`.gdextension`; `.gdignore` keeps this repo out of that project's scan until installed.

---

## 8. Minimal usage example

```gdscript
extends Node

var a: Node = null
var b: Node = null

func _ready() -> void:
    var target: Node = Node.new()
    target.name = "Target"
    add_child(target)

    a = BSL.slink(self, target)             # scan mode
    b = BSL.slink(self, target, "b")        # explicit mode

    # Normal access remains a native Node reference:
    if a != null and a is Node:
        pass

    BSL.sdel(target)                        # clears a and b, then auto-queues target
    assert(a == null)
    assert(b == null)
```

Auto mode for UI (no deletion-pipeline change):

```gdscript
extends Control

@onready var hp_label: Label = $HP

var target_ref: Node = null

func bind_target(target: Node) -> void:
    target_ref = BSL.alink(self, target, "target_ref")

func _on_target_native_deleted() -> void:
    # Even if the target was freed with plain queue_free(), target_ref is null
    # by the time the engine finishes destroying it.
    if target_ref == null:
        hp_label.text = "--"
```

A more complete smoke test (scan mode, explicit mode, value guard, null/repeated/unregistered
cases, owner-first deletion, native free, queue_free, owner destruction and reparenting for auto
links) lives in `addons/bsl/tests/bsl_test.gd` and can be run from
`addons/bsl/tests/bsl_test.tscn` after copying `addons/bsl` into a project. An interactive
performance test with batch generation/linking/deletion buttons for both modes is at
`addons/bsl/tests/bsl_benchmark.tscn`. An RTS-style stress scene with frequent retargeting,
short-burst unit deaths and high fan-in target deletion is at
`addons/bsl/tests/bsl_rts_benchmark.tscn`. This repository has not compiled or run them; the user is
expected to compile and run them.

---

## 9. Positioning compared with related mechanisms

| Mechanism | What it is | When the reference is checked | Auto-null on target destruction | Notes |
|---|---|---|---|---|
| **BSL / 双链 (this plugin)** | Raw `Node` member + external tables keyed by `ObjectID` | Never on member access; value-checked at cleanup | Explicit mode: only when deleted via `sdel`; auto mode: on native destruction | Zero read overhead; two modes; auto mode uses GDExtension instance-binding callbacks; local process; not thread-safe |
| `ObjectID` | 64-bit object handle, resolved with `ObjectDB` | Every use | No; you must resolve and check | Safe across free, but is an integer handle, not a reference |
| `is_instance_valid()` | Engine query on an object reference | Manually, before every use | No | Even `valid then use` has a lifetime window; does not traverse locals/containers |
| UE `UPROPERTY` / `TObjectPtr` | Reflection/GC-integrated object reference | Managed by the engine GC | Yes where GC/weak semantics apply | Needs engine GC/reflection support; Godot's Object model is not UE's |
| Qt `QPointer` | Guarded pointer to a `QObject` | On access, automatically nulled when the `QObject` is destroyed | Yes for `QObject` | Relies on Qt's QObject destruction notification; not available for arbitrary types |

BSL's tradeoff is explicit: reads are free and never wrapped; all bookkeeping cost is paid at link
and destruction/delete time. Explicit mode accepts the `sdel` contract; auto mode accepts the
native destruction-callback risks described in section 4 in exchange for not changing the
project's deletion code.
