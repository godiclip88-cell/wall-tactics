# Wall Tactics — CI smoke test (headless).
#
# Verifies the parse / scene-loading health of the whole project the way
# the real engine does — running as a scene WITH the project autoloads
# registered (per-script `--check-only` cannot resolve autoload singletons
# or cross-script class names, so it produces false positives):
#   1. every .gd script under res://scripts loads (compiles) cleanly,
#   2. every .tscn scene under res://scenes loads and instantiates,
#   3. the main scene boots on top of the real autoloads and survives
#      several frames.
#
# Run with:
#   godot --headless --path . res://tests/ci_smoke.tscn
# Exit code: 0 = healthy, 1 = failures.
extends Node

var _checked_scripts := 0
var _checked_scenes := 0
var _failures: Array[String] = []
var _main_instance: Node = null


func _ready() -> void:
        _walk("res://scripts", ".gd")
        _walk("res://scenes", ".tscn")
        await _check_main_scene()
        for f in _failures:
                printerr("SMOKE FAIL: " + f)
        print("ci_smoke: scripts=%d scenes=%d failures=%d" % [_checked_scripts, _checked_scenes, _failures.size()])
        get_tree().quit(0 if _failures.is_empty() else 1)


func _walk(path: String, ext: String) -> void:
        var dir := DirAccess.open(path)
        if dir == null:
                _failures.append("cannot open directory " + path)
                return
        dir.list_dir_begin()
        var entry := dir.get_next()
        while entry != "":
                var full := path + "/" + entry
                if dir.current_is_dir():
                        if not entry.begins_with("."):
                                _walk(full, ext)
                elif entry.ends_with(ext):
                        var resource: Resource = load(full)
                        if ext == ".gd":
                                _checked_scripts += 1
                                var script := resource as Script
                                if script == null:
                                        _failures.append("script failed to load: " + full)
                                elif not script.can_instantiate():
                                        _failures.append("script failed to compile: " + full)
                        else:
                                _checked_scenes += 1
                                var scene := resource as PackedScene
                                if scene == null:
                                        _failures.append("scene failed to load: " + full)
                                else:
                                        var inst: Node = scene.instantiate()
                                        if inst == null:
                                                _failures.append("scene failed to instantiate: " + full)
                                        elif full == "res://scenes/main.tscn":
                                                # Main scene is kept alive for the boot check below.
                                                _main_instance = inst
                                        else:
                                                inst.free()
                entry = dir.get_next()
        dir.list_dir_end()


func _check_main_scene() -> void:
        if _main_instance == null:
                _failures.append("main scene failed to load or instantiate: res://scenes/main.tscn")
                return
        get_tree().root.add_child.call_deferred(_main_instance)
        await get_tree().process_frame
        if not is_instance_valid(_main_instance) or not _main_instance.is_inside_tree():
                _failures.append("main scene did not attach to the tree")
                return
        for i in range(6):
                await get_tree().process_frame
        print("ci_smoke: main scene alive name=%s children=%d" % [_main_instance.name, _main_instance.get_child_count()])
        _main_instance.free()
