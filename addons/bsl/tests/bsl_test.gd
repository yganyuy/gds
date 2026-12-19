extends Node
## Minimal BiSafeLink smoke test.
##
## Copy addons/bsl (including this test) into a Godot project, then run this
## scene. The test intentionally only uses the public functions of class BSL.

var scan_ref: Node = null
var explicit_ref: Node = null
var guard_ref: Node = null
var guard_target: Node = null
var auto_ref: Node = null


func _ready() -> void:
    _test_scan_mode()
    _test_explicit_mode()
    _test_value_guard()
    _test_edge_cases()
    _test_owner_deleted_first()
    _test_auto_link_native_free()
    _test_auto_link_owner_destroyed()
    _test_auto_link_reparent()
    await _test_auto_link_queue_free()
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


func _test_auto_link_native_free() -> void:
    var target: Node = _make_node("AutoFreeTarget")
    auto_ref = BSL.alink(self, target, "auto_ref")
    assert(auto_ref == target, "alink must return the target itself")
    assert(BSL.is_slink(target), "auto-linked target must be reported as linked")
    assert(BSL.is_alink(target), "auto-linked target must be reported as auto-linked")
    assert(BSL.is_alink(self), "auto-linked owner must be reported as auto-linked")
    target.free()
    assert(auto_ref == null, "auto link must clear on native free()")
    assert(not BSL.is_alink(self), "owner must no longer be auto-linked")


func _test_auto_link_owner_destroyed() -> void:
    var target: Node = _make_node("AutoOwnerTarget")
    var owner_script: GDScript = load("res://addons/bsl/tests/bsl_test_owner.gd")
    var owner_node: Node = owner_script.new()
    owner_node.name = "AutoOwner"
    add_child(owner_node)

    var linked: Node = BSL.alink(owner_node, target, "target_ref")
    owner_node.set("target_ref", linked)
    assert(BSL.is_alink(target), "target must be auto-linked before owner deletion")

    owner_node.free()
    assert(not BSL.is_alink(target), "auto owner destruction must remove its outgoing registration")
    target.free()


func _test_auto_link_reparent() -> void:
    var target: Node = _make_node("AutoReparentTarget")
    auto_ref = BSL.alink(self, target, "auto_ref")
    remove_child(target)
    assert(auto_ref == target, "reparent must not clear an auto link")
    assert(BSL.is_alink(target), "reparent must not remove an auto link")
    add_child(target)
    assert(auto_ref == target, "reparent must keep the auto link")
    target.free()
    assert(auto_ref == null, "auto link must clear when the target is really freed")


func _test_auto_link_queue_free() -> void:
    var target: Node = _make_node("AutoQueuedTarget")
    auto_ref = BSL.alink(self, target, "auto_ref")
    assert(auto_ref == target, "queue_free test setup must link")
    target.queue_free()
    assert(auto_ref == target, "auto link stays until the engine frees the node")
    await get_tree().process_frame
    await get_tree().process_frame
    assert(auto_ref == null, "auto link must clear after queue_free")


func _exit_tree() -> void:
    BSL.flush_sdel()
