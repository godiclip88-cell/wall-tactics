# AIController — the async AI opponent node.
#
# Thin wrapper around the pure AIStrategist decision engine: adds the
# human-feel "thinking" delay (which does not tick while the game is
# paused), keeps match-scoped strategy state (the current strategic style
# and the signature of the AI's recent actions so it does not repeat
# itself), and emits a rules-compatible action dictionary. The action is
# ALWAYS validated by the rules engine through GameManager.request_action;
# if it were ever rejected, MainController falls back to a legal random
# pawn move so a match can never stall.
class_name AIController
extends Node

signal action_ready(action: Dictionary)

const Strategist := preload("res://scripts/ai/AIStrategist.gd")

var enabled := true
var difficulty := "medium"  # "easy" / "medium" / "hard" ("normal" -> medium)
var think_time := 0.6       # seconds; configurable via data/game_config.json
var config := {}            # ai_* overrides from GameManager.config

# v0.6.0 — strategic variety, scoped to one match:
var style := ""             # current strategic style (hysteresis across plies)
var _recent: Array = []     # this AI's last action signatures (anti-repetition)
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
        _rng.randomize()


## Called when a NEW match starts: the style classification and the
## repetition memory belong to one match and must not leak into the next.
func reset_match() -> void:
        style = ""
        _recent.clear()
        _rng.randomize()


func request_action(state: Dictionary, player: int) -> void:
        if not enabled:
                return
        _run(state, player)


func _run(state: Dictionary, player: int) -> void:
        # process_always=false: an AI timer does not tick while the game is paused.
        await get_tree().create_timer(think_time, false).timeout
        if not enabled:
                return
        # Style first (controller owns continuity so it persists between
        # plies), then hand everything to the pure strategist.
        style = Strategist.pick_style(state, player, _rng, style)
        var cfg := config.duplicate()
        cfg["style"] = style
        cfg["recent"] = _recent.duplicate()
        var action := Strategist.choose_action(state, player, difficulty, cfg)
        if action.is_empty():
                return
        _recent.push_front(Strategist.action_signature(action))
        if _recent.size() > 6:
                _recent.resize(6)
        action_ready.emit(action)
