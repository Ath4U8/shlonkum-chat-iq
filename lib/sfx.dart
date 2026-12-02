part of 'iq_NEW_secure.dart';

// ---------- أصوات الألعاب: تُولَّد بالكود بدون ملفات صوت ----------
enum SfxKind { click, tap, tile, flip, good, bad, win, lose, pop }

class Sfx {
  static bool enabled = true;
  static final List<AudioPlayer> _pool = [];
  static int _next = 0;
  static final Map<SfxKind, Uint8List> _cache = {};
  static final Random _r = Random(7);

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      enabled = p.getBool('sfx_on') ?? true;
    } catch (_) {}
  }

  static Future<void> setEnabled(bool v) async {
    enabled = v;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool('sfx_on', v);
    } catch (_) {}
  }

  // نغمة: [تردد، مدة، قوة] متتالية
  static Uint8List _wav(List<List<double>> notes, {double noise = 0}) {
    const rate = 22050;
    var total = 0.0;
    for (final n in notes) {
      total += n[1];
    }
    final count = (rate * total).toInt();
    final b = ByteData(44 + count * 2);
    void tag(int o, String s) {
      for (var i = 0; i < s.length; i++) {
        b.setUint8(o + i, s.codeUnitAt(i));
      }
    }

    tag(0, 'RIFF');
    b.setUint32(4, 36 + count * 2, Endian.little);
    tag(8, 'WAVE');
    tag(12, 'fmt ');
    b.setUint32(16, 16, Endian.little);
    b.setUint16(20, 1, Endian.little);
    b.setUint16(22, 1, Endian.little);
    b.setUint32(24, rate, Endian.little);
    b.setUint32(28, rate * 2, Endian.little);
    b.setUint16(32, 2, Endian.little);
    b.setUint16(34, 16, Endian.little);
    tag(36, 'data');
    b.setUint32(40, count * 2, Endian.little);
    var idx = 0;
    for (final n in notes) {
      final len = (rate * n[1]).toInt();
      for (var i = 0; i < len && idx < count; i++, idx++) {
        final t = i / rate;
        final env = exp(-(6.0 / n[1]) * t * 0.9) * (i < 60 ? i / 60 : 1.0);
        var v = n[0] > 0 ? sin(2 * pi * n[0] * t) : 0.0;
        if (noise > 0) v = v * (1 - noise) + (_r.nextDouble() * 2 - 1) * noise;
        b.setInt16(44 + idx * 2, (v * env * n[2] * 32767).toInt(),
            Endian.little);
      }
    }
    return b.buffer.asUint8List();
  }

  static Uint8List _make(SfxKind k) {
    switch (k) {
      case SfxKind.click:
        return _wav([
          [1200, 0.05, 0.35]
        ]);
      case SfxKind.tap:
        return _wav([
          [620, 0.09, 0.5]
        ]);
      case SfxKind.tile:
        // طقطقة خشبية: ضجيج قصير + نبضة منخفضة
        return _wav([
          [180, 0.07, 0.7],
          [140, 0.05, 0.5]
        ], noise: 0.45);
      case SfxKind.flip:
        return _wav([
          [500, 0.04, 0.4],
          [760, 0.06, 0.4]
        ], noise: 0.15);
      case SfxKind.good:
        return _wav([
          [784, 0.10, 0.5],
          [1175, 0.18, 0.5]
        ]);
      case SfxKind.bad:
        return _wav([
          [300, 0.12, 0.5],
          [200, 0.2, 0.5]
        ]);
      case SfxKind.win:
        return _wav([
          [523, 0.12, 0.5],
          [659, 0.12, 0.5],
          [784, 0.12, 0.5],
          [1047, 0.3, 0.55]
        ]);
      case SfxKind.lose:
        return _wav([
          [392, 0.16, 0.5],
          [330, 0.16, 0.5],
          [262, 0.3, 0.5]
        ]);
      case SfxKind.pop:
        return _wav([
          [900, 0.03, 0.5],
          [450, 0.08, 0.5]
        ], noise: 0.25);
    }
  }

  static Future<void> play(SfxKind k) async {
    if (!enabled) return;
    try {
      if (_pool.isEmpty) {
        for (var i = 0; i < 4; i++) {
          final p = AudioPlayer();
          await p.setPlayerMode(PlayerMode.lowLatency);
          _pool.add(p);
        }
      }
      final data = _cache.putIfAbsent(k, () => _make(k));
      final p = _pool[_next++ % _pool.length];
      await p.stop();
      await p.play(BytesSource(data), volume: 0.8);
    } catch (_) {}
  }
}

// زر كتم/تشغيل الأصوات للأشرطة العلوية في الألعاب
class SfxToggle extends StatefulWidget {
  const SfxToggle({super.key});
  @override
  State<SfxToggle> createState() => _SfxToggleState();
}

class _SfxToggleState extends State<SfxToggle> {
  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'الأصوات',
      icon: Icon(Sfx.enabled ? Icons.volume_up : Icons.volume_off,
          color: kGoldLight),
      onPressed: () async {
        await Sfx.setEnabled(!Sfx.enabled);
        if (mounted) setState(() {});
        if (Sfx.enabled) Sfx.play(SfxKind.click);
      },
    );
  }
}
