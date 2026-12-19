extends Control
## RTS-style stress test for BiSafeLink.
##
## Run addons/bsl/tests/bsl_rts_benchmark.tscn.
##
## It covers:
## - frequent target changes (a configurable percentage of units per frame);
## - unit deaths in short bursts during a simulation loop;
## - mass unit deletion in one batch (Delete Units);
## - high fan-in target deletion (set Targets = 1, Generate, Link All, Delete Targets);
## - explicit slink/sdel and automatic alink/native destruction modes.
##
## Each unit is a Node with a direct `target_ref: Node` member. No arrays or
## dictionaries are used for the link itself; the benchmark's own lists are
## only for choosing which nodes to operate on.
##
## Time measurements use Time.get_ticks_usec() and include the GDScript loop
## and normal Godot node work. Auto-mode unit deaths use queue_free(): the
## measurement is the queue_free call time, while actual cleanup happens at
## the end of the frame.

var units: Array[Node] = []
var targets: Array[Node] = []

var units_root: Node
var targets_root: Node

var units_spin: SpinBox
var targets_spin: SpinBox
var retarget_spin: SpinBox
var death_fraction_spin: SpinBox
var death_interval_spin: SpinBox
var duration_spin: SpinBox
var mode_option: OptionButton
var output_label: Label

var generate_button: Button
var link_button: Button
var start_button: Button
var stop_button: Button
var delete_targets_button: Button
var delete_units_button: Button
var reset_button: Button
var parameter_spins: Array[SpinBox] = []

var _working: bool = false
var _running: bool = false
var _stop_requested: bool = false
var _linked: bool = false
var _log_lines: PackedStringArray = PackedStringArray()


func _ready() -> void:
    units_root = Node.new()
    units_root.name = "BenchUnits"
    add_child(units_root)

    targets_root = Node.new()
    targets_root.name = "BenchTargets"
    add_child(targets_root)

    _build_ui()
    _update_buttons()
    _log("Ready. For high fan-in: set Targets = 1, Generate, Link All, then Delete Targets.")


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
    title.text = "BiSafeLink RTS Stress Test"
    vbox.add_child(title)

    var hint: Label = Label.new()
    hint.text = "Each unit holds one direct target_ref member. Run Loop retargets a percentage of units each frame and kills a percentage of units at the death interval. Frame samples measure only the plugin loop code, not renderer/physics time. For auto-mode deaths, queue_free() call time is measured; actual cleanup is deferred to frame end. High fan-in: set Targets = 1, Generate, Link All, Delete Targets."
    hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    vbox.add_child(hint)

    var params_grid: GridContainer = GridContainer.new()
    params_grid.columns = 2
    vbox.add_child(params_grid)

    units_spin = _make_spin(params_grid, "Units:", 100, 200000, 100, 2000)
    targets_spin = _make_spin(params_grid, "Targets:", 1, 200000, 1, 200)
    retarget_spin = _make_spin(params_grid, "Retarget % per frame:", 0, 100, 1, 5)
    death_fraction_spin = _make_spin(params_grid, "Death % per event:", 0, 100, 1, 5)
    death_interval_spin = _make_spin(params_grid, "Death interval (s):", 0.1, 10, 0.1, 0.5)
    duration_spin = _make_spin(params_grid, "Duration (s):", 1, 120, 1, 10)

    var mode_label: Label = Label.new()
    mode_label.text = "Mode:"
    params_grid.add_child(mode_label)

    mode_option = OptionButton.new()
    mode_option.add_item("Explicit: slink + sdel")
    mode_option.add_item("Auto: alink + native destruction")
    mode_option.select(0)
    mode_option.item_selected.connect(_on_mode_changed)
    params_grid.add_child(mode_option)

    var button_grid: GridContainer = GridContainer.new()
    button_grid.columns = 3
    vbox.add_child(button_grid)

    generate_button = _add_button(button_grid, "Generate", _on_generate_pressed)
    link_button = _add_button(button_grid, "Link All", _on_link_pressed)
    start_button = _add_button(button_grid, "Run Loop", _on_start_pressed)
    stop_button = _add_button(button_grid, "Stop", _on_stop_pressed)
    delete_targets_button = _add_button(button_grid, "Delete Targets", _on_delete_targets_pressed)
    delete_units_button = _add_button(button_grid, "Delete Units", _on_delete_units_pressed)
    reset_button = _add_button(button_grid, "Reset", _on_reset_pressed)

    output_label = Label.new()
    output_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    output_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
    output_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
    output_label.custom_minimum_size = Vector2(760.0, 0.0)
    vbox.add_child(output_label)


func _make_spin(parent: Container, label_text: String, min_value: float, max_value: float, step: float, value: float) -> SpinBox:
    var label: Label = Label.new()
    label.text = label_text
    parent.add_child(label)

    var spin: SpinBox = SpinBox.new()
    spin.min_value = min_value
    spin.max_value = max_value
    spin.step = step
    spin.value = value
    spin.allow_greater = true
    spin.custom_minimum_size = Vector2(160.0, 0.0)
    parent.add_child(spin)
    parameter_spins.append(spin)
    return spin


func _add_button(parent: Container, text: String, handler: Callable) -> Button:
    var button: Button = Button.new()
    button.text = text
    button.custom_minimum_size = Vector2(180.0, 0.0)
    button.pressed.connect(handler)
    parent.add_child(button)
    return button


func _update_buttons() -> void:
    if mode_option == null:
        return
    var idle: bool = not _working and not _running
    for spin in parameter_spins:
        spin.editable = idle
    mode_option.disabled = _working or _running or _linked
    generate_button.disabled = _working or _running
    link_button.disabled = _working or _running or _linked or units.is_empty() or targets.is_empty()
    start_button.disabled = _working or _running or not _linked or units.is_empty() or targets.is_empty()
    stop_button.disabled = not _running
    delete_targets_button.disabled = _working or _running or targets.is_empty()
    delete_units_button.disabled = _working or _running or units.is_empty()
    reset_button.disabled = _working or _running


func _set_working(value: bool) -> void:
    _working = value
    _update_buttons()


func _log(line: String) -> void:
    _log_lines.append(line)
    if _log_lines.size() > 200:
        _log_lines.remove_at(0)
    output_label.text = "\n".join(_log_lines)
    print(line)


func _mode_name() -> String:
    return "explicit" if mode_option.selected == 0 else "auto"


func _elapsed_ms(start_usec: int) -> float:
    return float(Time.get_ticks_usec() - start_usec) / 1000.0


func _on_mode_changed(_index: int) -> void:
    _log("Mode selected: " + _mode_name())


func _generate_pairs() -> void:
    var unit_count: int = int(units_spin.value)
    var target_count: int = int(targets_spin.value)
    if unit_count <= 0 or target_count <= 0:
        _log("Units and Targets must both be greater than 0.")
        return

    var owner_script: GDScript = load("res://addons/bsl/tests/bsl_test_owner.gd")
    if owner_script == null:
        _log("Cannot load bsl_test_owner.gd.")
        return

    var start: int = Time.get_ticks_usec()
    for i in range(unit_count):
        var unit: Node = owner_script.new()
        unit.name = "RTUnit_%d" % i
        units_root.add_child(unit)
        units.append(unit)

    for i in range(target_count):
        var target: Node = Node.new()
        target.name = "RTTarget_%d" % i
        targets_root.add_child(target)
        targets.append(target)

    var elapsed: float = _elapsed_ms(start)
    _linked = false
    _log("Generated %d units and %d targets in %.3f ms." % [unit_count, target_count, elapsed])


func _link_unit(unit: Node, target: Node) -> bool:
    var linked: Node = null
    if mode_option.selected == 0:
        linked = BSL.slink(unit, target, "target_ref")
    else:
        linked = BSL.alink(unit, target, "target_ref")
    if linked == null:
        return false
    unit.set("target_ref", linked)
    return true


func _link_all() -> void:
    if units.is_empty() or targets.is_empty():
        _log("Generate units and targets first.")
        return
    if _linked:
        _log("Already linked. Delete or Reset before linking again.")
        return

    var failures: int = 0
    var start: int = Time.get_ticks_usec()
    for unit in units:
        var target: Node = targets[randi() % targets.size()]
        if not is_instance_valid(unit) or not is_instance_valid(target):
            failures += 1
            continue
        if not _link_unit(unit, target):
            failures += 1
    var elapsed: float = _elapsed_ms(start)
    _linked = failures < units.size()
    _log("Linked %d units to %d targets (%s) in %.3f ms (%.2f us/unit), failures=%d." % [
        units.size() - failures,
        targets.size(),
        _mode_name(),
        elapsed,
        elapsed * 1000.0 / float(max(1, units.size())),
        failures,
    ])


func _count_cleared_units() -> int:
    var count: int = 0
    for unit in units:
        if is_instance_valid(unit) and unit.get("target_ref") == null:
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
    if units.is_empty():
        _log("No units are alive; Delete Targets would not measure owner member clearing.")

    var mode: int = mode_option.selected
    var count: int = targets.size()
    var cleared: int = 0

    if mode == 0:
        var start: int = Time.get_ticks_usec()
        for target in targets:
            if is_instance_valid(target):
                BSL.sdel(target)
        var elapsed: float = _elapsed_ms(start)
        cleared = _count_cleared_units()
        _log("Delete Targets (explicit sdel): %.3f ms for %d targets (%.2f us/target), cleared=%d/%d." % [
            elapsed,
            count,
            elapsed * 1000.0 / float(count),
            cleared,
            units.size(),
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
        cleared = _count_cleared_units()
        _log("Delete Targets (auto queue_free): queue_free calls %.3f ms, plus %.3f ms waiting two process frames; cleared=%d/%d." % [
            queue_elapsed,
            wait_elapsed,
            cleared,
            units.size(),
        ])
        targets.clear()

    _linked = false


func _delete_units() -> void:
    if units.is_empty():
        _log("No units to delete.")
        return

    var mode: int = mode_option.selected
    var count: int = units.size()
    var still_linked: int = 0

    if mode == 0:
        var start: int = Time.get_ticks_usec()
        for unit in units:
            if is_instance_valid(unit):
                BSL.sdel(unit)
        var elapsed: float = _elapsed_ms(start)
        await get_tree().process_frame
        await get_tree().process_frame
        still_linked = _count_still_linked_targets()
        _log("Delete Units (explicit sdel): %.3f ms for %d units (%.2f us/unit), targets still linked=%d." % [
            elapsed,
            count,
            elapsed * 1000.0 / float(count),
            still_linked,
        ])
    else:
        var start_queue: int = Time.get_ticks_usec()
        for unit in units:
            if is_instance_valid(unit):
                unit.queue_free()
        var queue_elapsed: float = _elapsed_ms(start_queue)

        var start_wait: int = Time.get_ticks_usec()
        await get_tree().process_frame
        await get_tree().process_frame
        var wait_elapsed: float = _elapsed_ms(start_wait)
        still_linked = _count_still_linked_targets()
        _log("Delete Units (auto queue_free): queue_free calls %.3f ms, plus %.3f ms waiting two process frames; targets still linked=%d." % [
            queue_elapsed,
            wait_elapsed,
            still_linked,
        ])

    units.clear()
    _linked = false


func _kill_units_batch(count: int) -> void:
    var mode: int = mode_option.selected
    for i in range(count):
        if units.is_empty():
            break
        var unit: Node = units.pop_back()
        if not is_instance_valid(unit):
            continue
        if mode == 0:
            BSL.sdel(unit)
        else:
            unit.queue_free()


func _stats(samples: PackedInt64Array) -> Dictionary:
    if samples.is_empty():
        return {"avg_ms": 0.0, "max_ms": 0.0, "p99_ms": 0.0}
    var sorted: Array[int] = []
    var total: int = 0
    for sample in samples:
        sorted.append(sample)
        total += sample
    sorted.sort()
    var p99_index: int = int(float(sorted.size() - 1) * 0.99)
    return {
        "avg_ms": float(total) / float(samples.size()) / 1000.0,
        "max_ms": float(sorted[sorted.size() - 1]) / 1000.0,
        "p99_ms": float(sorted[p99_index]) / 1000.0,
    }


func _run_simulation() -> void:
    _running = true
    _working = true
    _stop_requested = false
    _update_buttons()

    var duration_usec: int = int(duration_spin.value * 1000000.0)
    var death_interval_usec: int = int(death_interval_spin.value * 1000000.0)
    var start_usec: int = Time.get_ticks_usec()
    var next_death_usec: int = start_usec + death_interval_usec
    var samples: PackedInt64Array = PackedInt64Array()
    var retargeted: int = 0
    var retarget_failures: int = 0
    var death_events: int = 0
    var killed_units: int = 0
    var death_total_usec: int = 0
    var death_max_usec: int = 0

    _log("RTS loop started: units=%d targets=%d, %s, %.1f%% retarget/frame, %.1f%% deaths every %.2f s, duration %.1f s." % [
        units.size(),
        targets.size(),
        _mode_name(),
        retarget_spin.value,
        death_fraction_spin.value,
        death_interval_spin.value,
        duration_spin.value,
    ])

    while not _stop_requested and Time.get_ticks_usec() - start_usec < duration_usec:
        await get_tree().process_frame
        if _stop_requested:
            break
        if units.is_empty():
            _log("All units died; loop ending early.")
            break

        var frame_start: int = Time.get_ticks_usec()
        var retarget_count: int = int(round(float(units.size()) * retarget_spin.value / 100.0))
        if targets.is_empty():
            retarget_count = 0
        for i in range(retarget_count):
            var unit: Node = units[randi() % units.size()]
            var target: Node = targets[randi() % targets.size()]
            if not is_instance_valid(unit) or not is_instance_valid(target):
                retarget_failures += 1
                continue
            if _link_unit(unit, target):
                retargeted += 1
            else:
                retarget_failures += 1
        var retarget_usec: int = Time.get_ticks_usec() - frame_start
        samples.append(retarget_usec)

        var now_usec: int = Time.get_ticks_usec()
        if now_usec >= next_death_usec:
            next_death_usec = now_usec + death_interval_usec
            var kill_count: int = int(round(float(units.size()) * death_fraction_spin.value / 100.0))
            if kill_count < 1 and death_fraction_spin.value > 0.0 and not units.is_empty():
                kill_count = 1
            if kill_count > 0:
                kill_count = min(kill_count, units.size())
                var death_start: int = Time.get_ticks_usec()
                _kill_units_batch(kill_count)
                var death_usec: int = Time.get_ticks_usec() - death_start
                killed_units += kill_count
                death_events += 1
                death_total_usec += death_usec
                death_max_usec = max(death_max_usec, death_usec)

    await get_tree().process_frame
    await get_tree().process_frame

    var stats: Dictionary = _stats(samples)
    var death_avg_ms: float = 0.0
    if death_events > 0:
        death_avg_ms = float(death_total_usec) / float(death_events) / 1000.0
    _log("RTS loop stopped: frames=%d, retargets=%d, failures=%d, retarget ops avg=%.3f ms, max=%.3f ms, p99=%.3f ms; death events=%d, killed=%d, death-call avg=%.3f ms, max=%.3f ms; remaining units=%d, targets=%d." % [
        samples.size(),
        retargeted,
        retarget_failures,
        stats["avg_ms"],
        stats["max_ms"],
        stats["p99_ms"],
        death_events,
        killed_units,
        death_avg_ms,
        float(death_max_usec) / 1000.0,
        units.size(),
        targets.size(),
    ])

    _running = false
    _working = false
    _update_buttons()


func _reset_nodes() -> void:
    for unit in units:
        if is_instance_valid(unit):
            BSL.sdel(unit)
    for target in targets:
        if is_instance_valid(target):
            BSL.sdel(target)
    units.clear()
    targets.clear()
    _linked = false
    await get_tree().process_frame
    await get_tree().process_frame


func _on_generate_pressed() -> void:
    if _working or _running:
        return
    _set_working(true)
    await _reset_nodes()
    _generate_pairs()
    _set_working(false)


func _on_link_pressed() -> void:
    if _working or _running:
        return
    _set_working(true)
    _link_all()
    _set_working(false)


func _on_start_pressed() -> void:
    if _working or _running:
        return
    if not _linked or units.is_empty() or targets.is_empty():
        _log("Generate and Link All before starting the RTS loop.")
        return
    await _run_simulation()


func _on_stop_pressed() -> void:
    if _running:
        _stop_requested = true
        _log("Stop requested.")


func _on_delete_targets_pressed() -> void:
    if _working or _running:
        return
    _set_working(true)
    await _delete_targets()
    _set_working(false)


func _on_delete_units_pressed() -> void:
    if _working or _running:
        return
    _set_working(true)
    await _delete_units()
    _set_working(false)


func _on_reset_pressed() -> void:
    if _working or _running:
        return
    _set_working(true)
    await _reset_nodes()
    _log("Reset complete.")
    _set_working(false)
