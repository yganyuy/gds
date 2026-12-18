extends Node
## Minimal BiSafeLink smoke test.
##
## Copy addons/bsl (including this test) into a Godot project, then run this
## scene. The test intentionally only uses the public functions of class BSL.

var scan_ref: Node = null
var explicit_ref: Node = null
var guard_ref: Node = null
var guard_target: Node = null


func _ready() -> void:
    _test_scan_mode()
    _test_explicit_mode()
    _test_value_guard()
    _test_edge_cases()
    _test_owner_deleted_first()
    print("BSL tests completed.")


func _make_node(node_name: String) -> Node:
    var node: Node = Node.new()
    node.name = node_name
    add_child(node)
    return node


func _test_scan_mode() -> void:
    var target: Node = _make_node("ScanTarget")
    assert(not BSL.is_slink(target), "unregistered target must not be linked")
    scan_ref = BSL.slink(self, target)
    assert(scan_ref == target, "slink must return the target itself")
    assert(BSL.is_slink(self), "owner must be reported as linked")
    assert(BSL.is_slink(target), "target must be reported as linked")
    BSL.sdel(target)
    assert(target.is_queued_for_deletion(), "sdel must queue the node automatically")
    assert(not BSL.is_slink(target), "links must be gone after sdel")
    assert(scan_ref == null, "two-argument link must clear a direct member")


func _test_explicit_mode() -> void:
    var target: Node = _make_node("ExplicitTarget")
    explicit_ref = BSL.slink(self, target, "explicit_ref")
    assert(explicit_ref == target, "explicit slink must return the target itself")
    BSL.sdel(target)
    assert(explicit_ref == null, "three-argument link must clear the named member")
    assert(target.is_queued_for_deletion(), "sdel must queue the node automatically")


func _test_value_guard() -> void:
    var old_target: Node = _make_node("OldTarget")
    guard_target = _make_node("NewTarget")
    guard_ref = BSL.slink(self, old_target, "guard_ref")
    # Reassign without calling slink again.
    guard_ref = guard_target
    BSL.sdel(old_target)
    assert(guard_ref == guard_target, "value guard must not clear a reassigned member")

    var target: Node = guard_target
    guard_ref = null
    guard_target = null
    BSL.sdel(target)


func _test_edge_cases() -> void:
    assert(not BSL.is_slink(null), "null must not be reported as linked")
    BSL.sdel(null)

    var dummy: Node = _make_node("Unregistered")
    assert(not BSL.is_slink(dummy), "unregistered node must not be linked")
    BSL.sdel(dummy)
    BSL.sdel(dummy)
    assert(dummy.is_queued_for_deletion(), "unregistered sdel must still queue deletion")

    var target: Node = _make_node("PendingTarget")
    var null_owner_link: Node = BSL.slink(null, target)
    assert(null_owner_link == null, "slink with a null owner must return null")
    var null_target_link: Node = BSL.slink(self, null)
    assert(null_target_link == null, "slink with a null target must return null")

    BSL.sdel(target)
    var pending_link: Node = BSL.slink(self, target)
    assert(pending_link == null, "slink to a queued-deletion node must return null")


func _test_owner_deleted_first() -> void:
    var target: Node = _make_node("OwnerFirstTarget")
    var owner_script: GDScript = load("res://addons/bsl/tests/bsl_test_owner.gd")
    var owner_node: Node = owner_script.new()
    owner_node.name = "OwnerFirst"
    add_child(owner_node)

    var linked: Node = BSL.slink(owner_node, target, "target_ref")
    owner_node.set("target_ref", linked)
    assert(owner_node.get("target_ref") == target, "owner-first setup must link")

    # Owner dies first. Its outgoing registration must be removed so a later
    # target deletion neither crashes nor touches stale entries.
    BSL.sdel(owner_node)
    assert(not BSL.is_slink(target), "owner deletion must remove its outgoing registration")
    BSL.sdel(target)


func _exit_tree() -> void:
    BSL.flush_sdel()
