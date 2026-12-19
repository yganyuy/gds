extends Control
## Interactive performance benchmark for BiSafeLink.
##
## Run addons/bsl/tests/bsl_benchmark.tscn. The UI builds all controls at
## runtime. Generate pairs of owner/target nodes, link them with either
## explicit slink/sdel or automatic alink/native destruction, then measure
## deletion with the buttons. All times are wall-clock microseconds measured
## with Time.get_ticks_usec(); they include normal Godot node work, not only
## the plugin's bookkeeping.

var owners: Array[Node] = []
var targets: Array[Node] = []

var owners_root: Node
var targets_root: Node

var count_spin: SpinBox
var mode_option: OptionButton
var output_label: Label

var generate_button: Button
var link_button: Button
var delete_targets_button: Button
var delete_owners_button: Button
var reset_button: Button
var action_buttons: Array[Button] = []

var _busy: bool = false
var _linked: bool = false
var _log_lines: PackedStringArray = PackedStringArray()


func _ready() -> void:
    owners_root = Node.new()
    owners_root.name = "BenchOwners"
    add_child(owners_root)

    targets_root = Node.new()
    targets_root.name = "BenchTargets"
    add_child(targets_root)

    _build_ui()
    _update_buttons()
    _log("Ready. Choose a count and mode, then click Generate Pairs.")


func _build_ui() -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

    var margin: MarginContainer = MarginContainer.new()
    margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    margin.add_theme_constant_override("margin_left", 16)
    margin.add_theme_constant_override("margin_top", 16)
    margin.add_theme_constant_override("margin_right", 16)
    margin.add_theme_constant_override("margin_bottom", 16)
    add_child(margin)

    var vbox: VBoxContainer = VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 8)
    margin.add_child(vbox)

    var title: Label = Label.new()
    title.text = "BiSafeLink Performance Test"
    vbox.add_child(title)

    var hint: Label = Label.new()
    hint.text = "Explicit: Link uses BSL.slink; Delete uses BSL.sdel. Auto: Link uses BSL.alink; Delete uses normal queue_free and cleanup happens through the native destruction callback after the frame."
    hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    vbox.add_child(hint)

    var count_row: HBoxContainer = HBoxContainer.new()
    vbox.add_child(count_row)

    var count_label: Label = Label.new()
    count_label.text = "Pairs:"
    count_row.add_child(count_label)

    count_spin = SpinBox.new()
    count_spin.min_value = 100
    count_spin.max_value = 200000
    count_spin.step = 100
    count_spin.value = 1000
    count_spin.allow_greater = true
    count_spin.custom_minimum_size = Vector2(160.0, 0.0)
    count_row.add_child(count_spin)

    var mode_label: Label = Label.new()
    mode_label.text = "Mode:"
    count_row.add_child(mode_label)

    mode_option = OptionButton.new()
    mode_option.add_item("Explicit: slink + sdel")
    mode_option.add_item("Auto: alink + native destruction")
    mode_option.select(0)
    mode_option.item_selected.connect(_on_mode_changed)
    count_row.add_child(mode_option)

    var button_grid: GridContainer = GridContainer.new()
    button_grid.columns = 3
    vbox.add_child(button_grid)

    generate_button = _add_button(button_grid, "Generate Pairs", _on_generate_pressed)
    link_button = _add_button(button_grid, "Link All", _on_link_pressed)
    delete_targets_button = _add_button(button_grid, "Delete Targets", _on_delete_targets_pressed)
    delete_owners_button = _add_button(button_grid, "Delete Owners", _on_delete_owners_pressed)
    reset_button = _add_button(button_grid, "Reset", _on_reset_pressed)

    output_label = Label.new()
    output_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    output_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
    output_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
    output_label.custom_minimum_size = Vector2(760.0, 0.0)
    vbox.add_child(output_label)


func _add_button(parent: Container, text: String, handler: Callable) -> Button:
    var button: Button = Button.new()
    button.text = text
    button.custom_minimum_size = Vector2(200.0, 0.0)
    button.pressed.connect(handler)
    parent.add_child(button)
    action_buttons.append(button)
    return button


func _set_busy(value: bool) -> void:
    _busy = value
    _update_buttons()


func _update_buttons() -> void:
    if mode_option == null:
        return
    for button in action_buttons:
        button.disabled = _busy
    mode_option.disabled = _busy or _linked
    link_button.disabled = _busy or _linked or owners.is_empty() or targets.is_empty()
    delete_targets_button.disabled = _busy or targets.is_empty()
    delete_owners_button.disabled = _busy or owners.is_empty()


func _log(line: String) -> void:
    _log_lines.append(line)
    if _log_lines.size() > 200:
        _log_lines.remove_at(0)
    output_label.text = "\n".join(_log_lines)
    print(line)


func _mode_name() -> String:
    return "explicit" if mode_option.selected == 0 else "auto"


func _on_mode_changed(_index: int) -> void:
    _log("Mode selected: " + _mode_name())


func _elapsed_ms(start_usec: int) -> float:
    return float(Time.get_ticks_usec() - start_usec) / 1000.0


func _generate_pairs() -> void:
    var count: int = int(count_spin.value)
    if count <= 0:
        _log("Count must be greater than 0.")
        return

    var owner_script: GDScript = load("res://addons/bsl/tests/bsl_test_owner.gd")
    if owner_script == null:
        _log("Cannot load bsl_test_owner.gd.")
        return

    var start: int = Time.get_ticks_usec()
    for i in range(count):
        var owner: Node = owner_script.new()
        owner.name = "BenchOwner_%d" % i
        owners_root.add_child(owner)
        owners.append(owner)

        var target: Node = Node.new()
        target.name = "BenchTarget_%d" % i
        targets_root.add_child(target)
        targets.append(target)
    var elapsed: float = _elapsed_ms(start)
    _linked = false
    _log("Generated %d pairs in %.3f ms (%.2f us/pair)." % [count, elapsed, elapsed * 1000.0 / float(count)])


func _link_all() -> void:
    if owners.is_empty() or owners.size() != targets.size():
        _log("Generate pairs first.")
        return
    if _linked:
        _log("Already linked. Delete or Reset before linking again.")
        return

    var mode: int = mode_option.selected
    var failures: int = 0
    var start: int = Time.get_ticks_usec()
    for i in range(owners.size()):
        var owner: Node = owners[i]
        var target: Node = targets[i]
        if not is_instance_valid(owner) or not is_instance_valid(target):
            failures += 1
            continue

        var linked: Node = null
        if mode == 0:
            linked = BSL.slink(owner, target, "target_ref")
        else:
            linked = BSL.alink(owner, target, "target_ref")
        if linked == null:
            failures += 1
        else:
            owner.set("target_ref", linked)

    var elapsed: float = _elapsed_ms(start)
    _linked = failures < owners.size()
    _log("Linked %d pairs (%s) in %.3f ms (%.2f us/pair), failures=%d." % [
        owners.size() - failures,
        _mode_name(),
        elapsed,
        elapsed * 1000.0 / float(max(1, owners.size())),
        failures,
    ])


func _count_cleared_owners() -> int:
    var count: int = 0
    for owner in owners:
        if is_instance_valid(owner) and owner.get("target_ref") == null:
            count += 1
    return count


func _count_still_linked_targets() -> int:
    var count: int = 0
    for target in targets:
        if is_instance_valid(target) and (BSL.is_slink(target) or BSL.is_alink(target)):
            count += 1
    return count


func _delete_targets() -> void:
    if targets.is_empty():
        _log("No targets to delete.")
        return

    var mode: int = mode_option.selected
    var count: int = targets.size()
    var cleared: int = 0

    if mode == 0:
        var start: int = Time.get_ticks_usec()
        for target in targets:
            if is_instance_valid(target):
                BSL.sdel(target)
        var elapsed: float = _elapsed_ms(start)
        cleared = _count_cleared_owners()
        _log("Delete Targets (explicit sdel): %.3f ms for %d targets (%.2f us/target), cleared=%d/%d." % [
            elapsed,
            count,
            elapsed * 1000.0 / float(count),
            cleared,
            owners.size(),
        ])
        targets.clear()
        await get_tree().process_frame
        await get_tree().process_frame
    else:
        var start_queue: int = Time.get_ticks_usec()
        for target in targets:
            if is_instance_valid(target):
                target.queue_free()
        var queue_elapsed: float = _elapsed_ms(start_queue)

        var start_wait: int = Time.get_ticks_usec()
        await get_tree().process_frame
        await get_tree().process_frame
        var wait_elapsed: float = _elapsed_ms(start_wait)
        cleared = _count_cleared_owners()
        _log("Delete Targets (auto queue_free): queue_free calls %.3f ms, plus %.3f ms waiting two process frames; cleared=%d/%d." % [
            queue_elapsed,
            wait_elapsed,
            cleared,
            owners.size(),
        ])
        targets.clear()

    _linked = false


func _delete_owners() -> void:
    if owners.is_empty():
        _log("No owners to delete.")
        return

    var mode: int = mode_option.selected
    var count: int = owners.size()
    var still_linked: int = 0

    if mode == 0:
        var start: int = Time.get_ticks_usec()
        for owner in owners:
            if is_instance_valid(owner):
                BSL.sdel(owner)
        var elapsed: float = _elapsed_ms(start)
        await get_tree().process_frame
        await get_tree().process_frame
        still_linked = _count_still_linked_targets()
        _log("Delete Owners (explicit sdel): %.3f ms for %d owners (%.2f us/owner), targets still linked=%d." % [
            elapsed,
            count,
            elapsed * 1000.0 / float(count),
            still_linked,
        ])
    else:
        var start_queue: int = Time.get_ticks_usec()
        for owner in owners:
            if is_instance_valid(owner):
                owner.queue_free()
        var queue_elapsed: float = _elapsed_ms(start_queue)

        var start_wait: int = Time.get_ticks_usec()
        await get_tree().process_frame
        await get_tree().process_frame
        var wait_elapsed: float = _elapsed_ms(start_wait)
        still_linked = _count_still_linked_targets()
        _log("Delete Owners (auto queue_free): queue_free calls %.3f ms, plus %.3f ms waiting two process frames; targets still linked=%d." % [
            queue_elapsed,
            wait_elapsed,
            still_linked,
        ])

    owners.clear()
    _linked = false


func _reset_nodes() -> void:
    for owner in owners:
        if is_instance_valid(owner):
            BSL.sdel(owner)
    for target in targets:
        if is_instance_valid(target):
            BSL.sdel(target)
    owners.clear()
    targets.clear()
    _linked = false
    await get_tree().process_frame
    await get_tree().process_frame


func _on_generate_pressed() -> void:
    if _busy:
        return
    _set_busy(true)
    await _reset_nodes()
    _generate_pairs()
    _set_busy(false)


func _on_link_pressed() -> void:
    if _busy:
        return
    _set_busy(true)
    _link_all()
    _set_busy(false)
    _update_buttons()


func _on_delete_targets_pressed() -> void:
    if _busy:
        return
    _set_busy(true)
    await _delete_targets()
    _set_busy(false)


func _on_delete_owners_pressed() -> void:
    if _busy:
        return
    _set_busy(true)
    await _delete_owners()
    _set_busy(false)


func _on_reset_pressed() -> void:
    if _busy:
        return
    _set_busy(true)
    await _reset_nodes()
    _log("Reset complete.")
    _set_busy(false)
