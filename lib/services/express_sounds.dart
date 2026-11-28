import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Which Express sound to play.
enum ExpressSound { logo, passBy, bike, erick, pickup, truck }

/// Express vehicle sounds, made in code (no audio files): engines, horns
/// and bells, built once as short WAV clips and played with audioplayers.
class ExpressSounds {
  ExpressSounds._();

  static final ExpressSounds instance = ExpressSounds._();

  final Map<ExpressSound, Uint8List> _cache = {};

  /// The sound playing now, so a new tap cuts it off instead of piling up.
  AudioPlayer? _current;

  /// The sound for a vehicle key from TransportService.
  static ExpressSound forVehicle(String key) => switch (key) {
    'bike' => ExpressSound.bike,
    'erick' => ExpressSound.erick,
    'pickup' => ExpressSound.pickup,
    _ => ExpressSound.truck,
  };

  Future<void> play(ExpressSound sound) async {
    try {
      final bytes = _cache[sound] ??= _build(sound);
      // A fresh player each time: stopping a player that has nothing loaded
      // can fail on some platforms and silence every sound after it.
      final old = _current;
      final player = AudioPlayer();
      _current = player;
      if (old != null) {
        old.stop().whenComplete(old.dispose).ignore();
      }
      player.onPlayerComplete.first.then((_) {
        if (identical(_current, player)) _current = null;
        player.dispose();
      }).ignore();
      await player.play(BytesSource(bytes, mimeType: 'audio/wav'), volume: 1);
    } catch (e) {
      // No sound on this device: the app works the same without it.
      debugPrint('Express sound ${sound.name} could not play: $e');
    }
  }

  static Uint8List _build(ExpressSound sound) {
    switch (sound) {
      case ExpressSound.passBy:
        // Sound 16: a horn that swells, then drops in pitch as the truck
        // rushes past, with a rush of air and road underneath.
        final s = _Synth(1.25);
        s.tone(
          0,
          _Wave.saw,
          const [(0, 440), (0.45, 440), (0.9, 360)],
          0.07,
          1.1,
          attack: 0.3,
          lowpass: 1800,
        );
        s.tone(
          0,
          _Wave.saw,
          const [(0, 554), (0.45, 554), (0.9, 450)],
          0.06,
          1.1,
          attack: 0.3,
          lowpass: 1800,
        );
        s.noise(0, 1.1, 600, 0.08);
        return s.wav();
      case ExpressSound.logo:
        // Engine revs up and falls back, then "beep beep".
        final s = _Synth(1.6);
        s.tone(
          0,
          _Wave.saw,
          const [(0, 55), (0.45, 160), (1.0, 70)],
          0.25,
          1.05,
          attack: 0.08,
          lowpass: 700,
        );
        for (final at in const [1.05, 1.3]) {
          s.tone(
            at,
            _Wave.square,
            const [(0, 415)],
            0.07,
            0.17,
            attack: 0.02,
            hold: 0.12,
          );
          s.tone(
            at,
            _Wave.square,
            const [(0, 523)],
            0.07,
            0.17,
            attack: 0.02,
            hold: 0.12,
          );
        }
        return s.wav();
      case ExpressSound.bike:
        // Four-stroke motorbike "dug-dug-dug", revs, then a bright "peep-peep".
        final s = _Synth(1.6);
        s.tone(
          0,
          _Wave.saw,
          const [(0, 62), (0.25, 66), (0.6, 150), (0.85, 120), (1.1, 85)],
          0.18,
          1.15,
          lowpass: 650,
          wobbleHz: 9,
          wobbleDepth: 0.15,
        );
        s.tone(
          0,
          _Wave.square,
          const [(0, 31), (0.6, 75), (1.1, 42)],
          0.07,
          1.1,
          lowpass: 300,
          wobbleHz: 9,
          wobbleDepth: 0.06,
        );
        s.noise(0, 1.05, 450, 0.06);
        for (final at in const [1.15, 1.33]) {
          s.tone(
            at,
            _Wave.square,
            const [(0, 620)],
            0.05,
            0.13,
            attack: 0.02,
            lowpass: 3000,
          );
          s.tone(
            at,
            _Wave.square,
            const [(0, 780)],
            0.04,
            0.13,
            attack: 0.02,
            lowpass: 3000,
          );
        }
        return s.wav();
      case ExpressSound.erick:
        // Electric whine rising, then a bicycle bell: "tring tring".
        final s = _Synth(1.6);
        s.tone(
          0,
          _Wave.sine,
          const [(0, 260), (0.6, 820), (1.0, 640)],
          0.12,
          1.0,
        );
        s.tone(0, _Wave.triangle, const [(0, 520), (0.6, 1640)], 0.03, 0.9);
        s.noise(0, 0.8, 900, 0.02);
        for (final at in const [1.0, 1.22]) {
          s.tone(
            at,
            _Wave.sine,
            const [(0, 2100), (0.2, 2080)],
            0.09,
            0.3,
            attack: 0.01,
          );
          s.tone(
            at,
            _Wave.sine,
            const [(0, 3150), (0.2, 3120)],
            0.04,
            0.25,
            attack: 0.01,
          );
        }
        return s.wav();
      case ExpressSound.pickup:
        // Ace mini truck: small diesel clatter, a little rev, nasal "pom-pom".
        final s = _Synth(1.55);
        s.tone(
          0,
          _Wave.square,
          const [(0, 58), (0.3, 62), (0.65, 92), (1.0, 70)],
          0.11,
          1.05,
          lowpass: 520,
          wobbleHz: 26,
          wobbleDepth: 0.08,
        );
        s.tone(
          0,
          _Wave.saw,
          const [(0, 116), (0.65, 184), (1.0, 140)],
          0.05,
          1.0,
          lowpass: 900,
        );
        s.noise(0, 0.95, 750, 0.05);
        for (final at in const [1.05, 1.27]) {
          s.tone(
            at,
            _Wave.saw,
            const [(0, 349)],
            0.06,
            0.16,
            attack: 0.015,
            hold: 0.11,
            lowpass: 1500,
          );
          s.tone(
            at,
            _Wave.saw,
            const [(0, 370)],
            0.06,
            0.16,
            attack: 0.015,
            hold: 0.11,
            lowpass: 1500,
          );
        }
        return s.wav();
      case ExpressSound.truck:
        // Big diesel: deep knocking rumble, then a long low horn.
        final s = _Synth(1.8);
        s.tone(
          0,
          _Wave.square,
          const [(0, 42), (0.5, 70), (1.1, 50)],
          0.13,
          1.15,
          lowpass: 380,
          wobbleHz: 14,
          wobbleDepth: 0.09,
        );
        s.tone(
          0,
          _Wave.saw,
          const [(0, 84), (0.5, 140), (1.1, 100)],
          0.06,
          1.1,
          lowpass: 600,
        );
        s.noise(0, 1.0, 300, 0.06);
        s.tone(
          1.15,
          _Wave.saw,
          const [(0, 233)],
          0.08,
          0.55,
          attack: 0.04,
          hold: 0.45,
          lowpass: 1200,
        );
        s.tone(
          1.15,
          _Wave.saw,
          const [(0, 294)],
          0.08,
          0.55,
          attack: 0.04,
          hold: 0.45,
          lowpass: 1200,
        );
        return s.wav();
    }
  }
}

enum _Wave { sine, square, saw, triangle }

/// A tiny mono synthesiser that renders into a buffer and saves 16-bit WAV.
class _Synth {
  static const rate = 22050;
  final Float64List buf;
  final _rng = math.Random(7);

  _Synth(double seconds) : buf = Float64List((seconds * rate).ceil());

  /// Exponential envelope: rises to [vol] over [attack], holds until [hold]
  /// (if given), then falls away by [dur].
  static double _env(
    double t,
    double vol,
    double dur,
    double attack,
    double? hold,
  ) {
    const floor = 0.0001;
    if (t < attack) return floor * math.pow(vol / floor, t / attack);
    final h = hold ?? attack;
    if (t < h) return vol;
    if (t >= dur) return 0;
    return vol * math.pow(floor / vol, (t - h) / (dur - h));
  }

  /// Pitch follows [path] (seconds, hz), sliding exponentially between points.
  static double _freq(List<(double, double)> path, double t) {
    if (t <= path.first.$1 || path.length == 1) return path.first.$2;
    for (var i = 1; i < path.length; i++) {
      final (t0, f0) = path[i - 1];
      final (t1, f1) = path[i];
      if (t <= t1) return f0 * math.pow(f1 / f0, (t - t0) / (t1 - t0));
    }
    return path.last.$2;
  }

  void tone(
    double start,
    _Wave wave,
    List<(double, double)> path,
    double vol,
    double dur, {
    double attack = 0.04,
    double? hold,
    double? lowpass,
    double? wobbleHz,
    double wobbleDepth = 0,
  }) {
    final from = (start * rate).round();
    final n = (dur * rate).round();
    final a = lowpass == null
        ? 1.0
        : 1 - math.exp(-2 * math.pi * lowpass / rate);
    var phase = 0.0;
    var y = 0.0;
    for (var i = 0; i < n && from + i < buf.length; i++) {
      final t = i / rate;
      phase += _freq(path, t) / rate;
      final p = phase - phase.floorToDouble();
      final x = switch (wave) {
        _Wave.sine => math.sin(2 * math.pi * p),
        _Wave.square => p < 0.5 ? 1.0 : -1.0,
        _Wave.saw => 2 * p - 1,
        _Wave.triangle => 1 - 4 * (p - 0.5).abs(),
      };
      y += a * (x - y);
      var g = _env(t, vol, dur, attack, hold);
      if (wobbleHz != null) {
        // Putt-putt: the volume pulses like an engine firing.
        g = math.max(0, g + wobbleDepth * math.sin(2 * math.pi * wobbleHz * t));
      }
      buf[from + i] += y * g;
    }
  }

  /// Band-passed noise: exhaust, road and tyre hiss.
  void noise(double start, double dur, double freq, double vol) {
    final from = (start * rate).round();
    final n = (dur * rate).round();
    final f = 2 * math.sin(math.pi * freq / rate);
    var low = 0.0;
    var band = 0.0;
    for (var i = 0; i < n && from + i < buf.length; i++) {
      final x = _rng.nextDouble() * 2 - 1;
      low += f * band;
      final high = x - low - band;
      band += f * high;
      buf[from + i] += band * _env(i / rate, vol, dur, 0.1, null);
    }
  }

  Uint8List wav() {
    final data = ByteData(44 + buf.length * 2);
    void str(int at, String s) {
      for (var i = 0; i < s.length; i++) {
        data.setUint8(at + i, s.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    data.setUint32(4, 36 + buf.length * 2, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little); // PCM
    data.setUint16(22, 1, Endian.little); // mono
    data.setUint32(24, rate, Endian.little);
    data.setUint32(28, rate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    str(36, 'data');
    data.setUint32(40, buf.length * 2, Endian.little);
    for (var i = 0; i < buf.length; i++) {
      // Soft clip so stacked sounds never crackle.
      final v = (_tanh(buf[i] * 1.6) * 32000).round();
      data.setInt16(44 + i * 2, v, Endian.little);
    }
    return data.buffer.asUint8List();
  }

  static double _tanh(double x) {
    final e = math.exp(2 * x);
    return (e - 1) / (e + 1);
  }
}
