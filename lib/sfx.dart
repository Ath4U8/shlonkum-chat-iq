part of 'main.dart';

// ---------- أصوات الألعاب والمحادثة: تُولَّد بالكود بدون ملفات صوت ----------
enum SfxKind {
  click,
  tap,
  tile,
  flip,
  good,
  bad,
  win,
  lose,
  draw,
  pop,
  send,
  pour,
  full,
  select,
  undo,
  round,
}

// طبقة صوتية واحدة: نغمة أو ضجيج، مع انزلاق تردد وبداية زمنية
class _Lyr {
  final double at; // بداية الطبقة بالثواني
  final double dur; // مدتها
  final double f0; // التردد في البداية (0 = ضجيج فقط)
  final double f1; // التردد في النهاية
  final double vol;
  final double noise; // 0 نغمة صافية .. 1 ضجيج فقط
  final double bright; // سطوع الضجيج (0.1 غامق .. 0.9 حاد)
  final double vib; // عمق الاهتزاز
  final double attack;
  final double decay;
  final int wave; // 0 جيبية، 1 مثلثية، 2 مربعة
  _Lyr(
    this.at,
    this.dur,
    this.f0, {
    double? f1,
    this.vol = 0.5,
    this.noise = 0,
    this.bright = 0.35,
    this.vib = 0,
    this.attack = 0.004,
    this.decay = 6,
    this.wave = 0,
  }) : f1 = f1 ?? f0;
}

class Sfx {
  static bool enabled = true;
  static final List<AudioPlayer> _pool = [];
  static AudioPlayer? _long;
  static int _next = 0;
  static final Map<SfxKind, Uint8List> _cache = {};
  static final Random _r = Random(7);
  static const int _rate = 22050;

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

  // يخلط الطبقات كلها في ملف WAV واحد
  static Uint8List _mix(List<_Lyr> layers) {
    var total = 0.0;
    for (final l in layers) {
      if (l.at + l.dur > total) total = l.at + l.dur;
    }
    total += 0.05;
    final count = (_rate * total).toInt();
    final buf = List<double>.filled(count, 0.0);

    for (final l in layers) {
      final n = (_rate * l.dur).toInt();
      final s0 = (_rate * l.at).toInt();
      if (n <= 0) continue;
      var phase = 0.0;
      var lp = 0.0;
      for (var i = 0; i < n; i++) {
        final idx = s0 + i;
        if (idx >= count) break;
        final t = i / _rate;
        final p = i / n;
        var f = l.f0 + (l.f1 - l.f0) * p;
        if (l.vib > 0) f *= 1 + l.vib * sin(2 * pi * 6 * t);
        phase += 2 * pi * f / _rate;
        double v;
        if (l.wave == 1) {
          v = (2 / pi) * asin(sin(phase));
        } else if (l.wave == 2) {
          v = sin(phase) >= 0 ? 0.6 : -0.6;
        } else {
          v = sin(phase);
        }
        if (l.noise > 0) {
          final nz = _r.nextDouble() * 2 - 1;
          lp += l.bright * (nz - lp);
          v = v * (1 - l.noise) + lp * 2.2 * l.noise;
        }
        final att = t < l.attack ? t / l.attack : 1.0;
        final env = att * exp(-l.decay * p);
        buf[idx] += v * env * l.vol;
      }
    }

    var peak = 0.0;
    for (final v in buf) {
      final a = v.abs();
      if (a > peak) peak = a;
    }
    final scale = peak > 0.92 ? 0.92 / peak : 1.0;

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
    b.setUint32(24, _rate, Endian.little);
    b.setUint32(28, _rate * 2, Endian.little);
    b.setUint16(32, 2, Endian.little);
    b.setUint16(34, 16, Endian.little);
    tag(36, 'data');
    b.setUint32(40, count * 2, Endian.little);
    for (var i = 0; i < count; i++) {
      final s = (buf[i] * scale * 32767).toInt();
      b.setInt16(44 + i * 2, s, Endian.little);
    }
    return b.buffer.asUint8List();
  }

  // نغمة جرس: أساسي + توافقي أعلى
  static List<_Lyr> _bell(double at, double f, double dur, double vol) => [
        _Lyr(at, dur, f, vol: vol, decay: 5),
        _Lyr(at, dur * 0.7, f * 2.0, vol: vol * 0.35, decay: 7),
      ];

  // تصفيق جمهور: مئات الضربات القصيرة بكثافة تتصاعد ثم تخفت
  static List<_Lyr> _applause(double at, double len, int claps, int seed) {
    final r = Random(seed);
    final out = <_Lyr>[];
    for (var k = 0; k < claps; k++) {
      final u = r.nextDouble();
      // كثافة أعلى في الوسط
      final pos = (u * u * (3 - 2 * u)) * 0.5 + u * 0.5;
      out.add(_Lyr(
        at + pos * len,
        0.02 + r.nextDouble() * 0.03,
        0,
        noise: 1,
        bright: 0.55 + r.nextDouble() * 0.35,
        vol: 0.22 + r.nextDouble() * 0.3,
        attack: 0.001,
        decay: 5,
      ));
    }
    return out;
  }

  // هتاف جمهور: عدة أصوات "آآآه" مرتفعة تتصاعد قليلاً
  static List<_Lyr> _cheer(double at, double len, int seed) {
    final r = Random(seed);
    final out = <_Lyr>[];
    for (var k = 0; k < 7; k++) {
      final base = 330 + r.nextDouble() * 260;
      final st = at + r.nextDouble() * 0.25;
      out.add(_Lyr(st, len, base,
          f1: base * 1.18,
          wave: 1,
          vib: 0.025,
          vol: 0.1,
          noise: 0.18,
          bright: 0.2,
          attack: 0.12,
          decay: 2.4));
      // صدى الحنجرة
      out.add(_Lyr(st, len, base * 2.1,
          f1: base * 2.4, vib: 0.03, vol: 0.04, attack: 0.15, decay: 2.8));
    }
    return out;
  }

  static List<_Lyr> _layers(SfxKind k) {
    switch (k) {
      case SfxKind.click:
        return [
          _Lyr(0, 0.04, 1500, vol: 0.3, decay: 8),
          _Lyr(0, 0.02, 0, noise: 1, bright: 0.8, vol: 0.15, decay: 8),
        ];
      case SfxKind.tap:
        return [
          _Lyr(0, 0.08, 720, f1: 540, vol: 0.45, decay: 6),
          _Lyr(0, 0.03, 0, noise: 1, bright: 0.7, vol: 0.12, decay: 8),
        ];
      case SfxKind.tile:
        // طقطقة خشبية
        return [
          _Lyr(0, 0.07, 170, f1: 120, vol: 0.75, decay: 7),
          _Lyr(0, 0.035, 0, noise: 1, bright: 0.45, vol: 0.5, decay: 7),
          _Lyr(0.045, 0.05, 130, vol: 0.4, decay: 7),
        ];
      case SfxKind.flip:
        // قلب بطاقة
        return [
          _Lyr(0, 0.07, 0, noise: 1, bright: 0.65, vol: 0.4, attack: 0.01, decay: 4),
          _Lyr(0.03, 0.06, 500, f1: 900, vol: 0.18, decay: 6),
        ];
      case SfxKind.good:
        return [..._bell(0, 784, 0.16, 0.45), ..._bell(0.1, 1175, 0.3, 0.5)];
      case SfxKind.bad:
        // طنين خطأ
        return [
          _Lyr(0, 0.28, 170, f1: 110, wave: 2, vol: 0.32, decay: 3),
          _Lyr(0, 0.28, 225, f1: 150, wave: 2, vol: 0.2, decay: 3),
        ];
      case SfxKind.pop:
        return [
          _Lyr(0, 0.08, 950, f1: 320, vol: 0.5, decay: 6),
          _Lyr(0, 0.03, 0, noise: 1, bright: 0.5, vol: 0.2, decay: 7),
        ];
      case SfxKind.send:
        // صوت إرسال الرسالة: وشوشة صاعدة ثم نقرة
        return [
          _Lyr(0, 0.11, 0, noise: 1, bright: 0.5, vol: 0.2, attack: 0.02, decay: 3),
          _Lyr(0, 0.11, 520, f1: 1500, vol: 0.38, decay: 3.5),
          _Lyr(0.1, 0.07, 2100, vol: 0.28, decay: 6),
          _Lyr(0.1, 0.04, 0, noise: 1, bright: 0.8, vol: 0.12, decay: 7),
        ];
      case SfxKind.pour:
        // صب ماء: خرير + فقاعات
        final r = Random(21);
        final out = <_Lyr>[
          _Lyr(0, 0.42, 0, noise: 1, bright: 0.22, vol: 0.4, attack: 0.04, decay: 2.2),
        ];
        for (var i = 0; i < 8; i++) {
          final f = 320 + r.nextDouble() * 380;
          out.add(_Lyr(0.02 + i * 0.045 + r.nextDouble() * 0.02,
              0.05 + r.nextDouble() * 0.03, f,
              f1: f * 1.9, vol: 0.28, decay: 4));
        }
        return out;
      case SfxKind.full:
        // اكتمال أنبوب: رنين بلوري
        return [
          ..._bell(0, 1319, 0.2, 0.35),
          ..._bell(0.07, 1568, 0.2, 0.35),
          ..._bell(0.14, 2093, 0.4, 0.4),
        ];
      case SfxKind.select:
        return [
          _Lyr(0, 0.06, 680, f1: 880, vol: 0.35, decay: 6),
        ];
      case SfxKind.undo:
        return [
          _Lyr(0, 0.12, 700, f1: 380, vol: 0.38, decay: 4),
        ];
      case SfxKind.round:
        return [..._bell(0, 659, 0.18, 0.4), ..._bell(0.14, 523, 0.3, 0.4)];
      case SfxKind.draw:
        return [
          ..._bell(0, 523, 0.22, 0.4),
          ..._bell(0.2, 523, 0.4, 0.4),
        ];
      case SfxKind.lose:
        // "ووو" حزينة نازلة + تنهيدة جمهور
        return [
          _Lyr(0, 0.3, 392, wave: 1, vib: 0.01, vol: 0.4, decay: 3),
          _Lyr(0.28, 0.3, 349, wave: 1, vib: 0.01, vol: 0.4, decay: 3),
          _Lyr(0.56, 0.3, 311, wave: 1, vib: 0.01, vol: 0.4, decay: 3),
          _Lyr(0.84, 0.8, 262, f1: 196, wave: 1, vib: 0.03, vol: 0.45, decay: 2.5),
          ..._cheer(0.15, 1.2, 5).map((l) => _Lyr(
                l.at,
                l.dur,
                l.f0 * 0.7,
                f1: l.f0 * 0.5,
                wave: 1,
                vib: 0.03,
                vol: l.vol * 0.7,
                noise: l.noise,
                bright: 0.15,
                attack: 0.15,
                decay: 2.4,
              )),
        ];
      case SfxKind.win:
        // فانفير + تصفيق + هتاف
        return [
          ..._bell(0, 523, 0.16, 0.45),
          ..._bell(0.13, 659, 0.16, 0.45),
          ..._bell(0.26, 784, 0.16, 0.45),
          ..._bell(0.39, 1047, 0.6, 0.55),
          ..._applause(0.3, 2.2, 150, 11),
          ..._cheer(0.35, 1.5, 3),
        ];
    }
  }

  static bool _isLong(SfxKind k) =>
      k == SfxKind.win || k == SfxKind.lose || k == SfxKind.draw;

  static Future<void> play(SfxKind k) async {
    if (!enabled) return;
    try {
      // الوضع العادي (وليس lowLatency): هو الذي يدعم BytesSource على اندرويد
      final data = _cache.putIfAbsent(k, () => _mix(_layers(k)));
      if (_isLong(k)) {
        _long ??= AudioPlayer();
        await _long!.stop();
        await _long!.play(BytesSource(data), volume: 1.0);
        return;
      }
      if (_pool.isEmpty) {
        for (var i = 0; i < 5; i++) {
          _pool.add(AudioPlayer());
        }
      }
      final p = _pool[_next++ % _pool.length];
      await p.play(BytesSource(data), volume: 0.9);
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
