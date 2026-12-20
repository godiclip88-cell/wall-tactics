# AudioManager — SFX playback service (autoload).
#
# Stage 2: every effect is synthesized procedurally at startup into
# AudioStreamWAV resources, so the project ships zero binary audio files
# and still plays real sounds (UI clicks, pawn moves, wall knocks, win /
# lose stingers, invalid-action buzz). Dropping named .ogg files into
# assets/audio/ still overrides the synthesized ones (stage-1 behaviour).
extends Node

const SFX_NAMES := ["click", "select", "move", "wall", "win", "lose", "invalid"]

const SAMPLE_RATE := 22050

var _streams := {}
var _players := {}


func _ready() -> void:
        for sfx_name in SFX_NAMES:
                var player := AudioStreamPlayer.new()
                player.name = "SFX_" + sfx_name.capitalize()
                add_child(player)
                _players[sfx_name] = player
                var path := "res://assets/audio/%s.ogg" % sfx_name
                if ResourceLoader.exists(path):
                        _streams[sfx_name] = load(path)
                else:
                        _streams[sfx_name] = _synthesize(sfx_name)


func play(sfx_name: String) -> void:
        if not _players.has(sfx_name):
                return
        var sm := get_node_or_null("/root/SaveManager")
        if sm != null and sm.has_method("get_setting") and not bool(sm.get_setting("sound", true)):
                return
        if not _streams.has(sfx_name):
                return
        var player: AudioStreamPlayer = _players[sfx_name]
        player.stream = _streams[sfx_name]
        player.play()


## Future hook for BGM (online/ads stages). Kept modular from day one.
func play_music(_stream_path: String) -> void:
        pass


# ------------------------------------------------------------- synthesis

func _synthesize(sfx_name: String) -> AudioStreamWAV:
        var samples := PackedFloat32Array()
        match sfx_name:
                "click":
                        samples = _tone(820.0, 690.0, 0.07, 0.42, 0.0)
                "select":
                        samples = _tone(610.0, 660.0, 0.06, 0.35, 0.0)
                "move":
                        samples = _tone(210.0, 120.0, 0.15, 0.6, 0.01)
                "wall":
                        samples = _mix(
                                _tone(115.0, 88.0, 0.17, 0.65, 0.008),
                                _noise(0.045, 0.30))
                "invalid":
                        samples = _mix(
                                _tone(150.0, 118.0, 0.17, 0.42, 0.0),
                                _noise(0.10, 0.10))
                "win":
                        samples = _melody([523.25, 659.25, 783.99, 1046.5], 0.13, 0.5)
                "lose":
                        samples = _melody([392.0, 311.13, 246.94], 0.17, 0.42)
                _:
                        samples = _tone(440.0, 440.0, 0.1, 0.3, 0.0)
        return _to_wav(samples)


func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
        var wav := AudioStreamWAV.new()
        wav.format = AudioStreamWAV.FORMAT_16_BITS
        wav.mix_rate = SAMPLE_RATE
        wav.stereo = false
        var bytes := PackedByteArray()
        bytes.resize(samples.size() * 2)
        for i in samples.size():
                var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
                bytes.encode_s16(i * 2, v)
        wav.data = bytes
        return wav


## One sweeping sine with a fast attack and exponential decay.
func _tone(f_start: float, f_end: float, dur: float, vol: float, attack: float) -> PackedFloat32Array:
        var n := int(dur * SAMPLE_RATE)
        var out := PackedFloat32Array()
        out.resize(n)
        var phase := 0.0
        for i in n:
                var t := float(i) / float(n)
                var freq: float = lerpf(f_start, f_end, t)
                phase += TAU * freq / float(SAMPLE_RATE)
                var env: float = 1.0
                if attack > 0.0 and t < attack:
                        env = t / attack
                env *= exp(-3.2 * t)
                out[i] = sin(phase) * vol * env
        return out


func _noise(dur: float, vol: float) -> PackedFloat32Array:
        var n := int(dur * SAMPLE_RATE)
        var out := PackedFloat32Array()
        out.resize(n)
        for i in n:
                var t := float(i) / float(n)
                out[i] = (randf() * 2.0 - 1.0) * vol * exp(-9.0 * t)
        return out


func _melody(freqs: Array, note_dur: float, vol: float) -> PackedFloat32Array:
        var out := PackedFloat32Array()
        for f in freqs:
                out.append_array(_tone(float(f), float(f), note_dur, vol, 0.02))
        return out


func _mix(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedFloat32Array:
        var n := maxi(a.size(), b.size())
        var out := PackedFloat32Array()
        out.resize(n)
        for i in n:
                var va := a[i] if i < a.size() else 0.0
                var vb := b[i] if i < b.size() else 0.0
                out[i] = clampf(va + vb, -1.0, 1.0)
        return out
