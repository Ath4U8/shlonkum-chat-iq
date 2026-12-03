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

// طبقة صوتية واحدة: نغمة أو ضجيج مفلتر، مع انزلاق تردد وبداية زمنية
class _Lyr {
  final double at;
  final double dur;
  final double f0; // 0 = ضجيج فقط
  final double f1;
  final double vol;
  final double noise; // 0 نغمة .. 1 ضجيج
  final double hi; // مرشح تمرير منخفض للضجيج (0.05 غامق .. 0.8 حاد)
  final double lo; // يقص الترددات الواطئة (0 = بدون)
  final double am; // تموّج الصوت (للجمهور والماء)
  final double vib;
  final double attack;
  final double decay;
  final int wave; // 0 جيبية، 1 مثلثية
  _Lyr(
    this.at,
    this.dur,
    this.f0, {
    double? f1,
    this.vol = 0.5,
    this.noise = 0,
    this.hi = 0.3,
    this.lo = 0,
    this.am = 0,
    this.vib = 0,
    this.attack = 0.006,
    this.decay = 6,
    this.wave = 0,
  }) : f1 = f1 ?? f0;
}

class Sfx {
  static bool enabled = true;
  static final Map<SfxKind, AudioPlayer> _players = {};
  static final Map<SfxKind, String> _files = {};
  static final Map<SfxKind, Uint8List> _cache = {};
  static final Random _r = Random(7);
  static const int _rate = 44100;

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

  // يخلط الطبقات في WAV واحد بعلو ثابت (بدون تضخيم تلقائي)
  static Uint8List _mix(List<_Lyr> layers) {
    var total = 0.0;
    for (final l in layers) {
      if (l.at + l.dur > total) total = l.at + l.dur;
    }
    total += 0.04;
    final count = (_rate * total).toInt();
    final buf = List<double>.filled(count, 0.0);

    for (final l in layers) {
      final n = (_rate * l.dur).toInt();
      final s0 = (_rate * l.at).toInt();
      if (n <= 0) continue;
      var phase = 0.0;
      var lpHi = 0.0;
      var lpLo = 0.0;
      final ph1 = _r.nextDouble() * 6.28;
      final ph2 = _r.nextDouble() * 6.28;
      for (var i = 0; i < n; i++) {
        final idx = s0 + i;
        if (idx >= count) break;
        final t = i / _rate;
        final p = i / n;
        var v = 0.0;
        if (l.f0 > 0) {
          var f = l.f0 + (l.f1 - l.f0) * p;
          if (l.vib > 0) f *= 1 + l.vib * sin(2 * pi * 5.5 * t);
          phase += 2 * pi * f / _rate;
          v = l.wave == 1 ? (2 / pi) * asin(sin(phase)) : sin(phase);
        }
        if (l.noise > 0) {
          final nz = _r.nextDouble() * 2 - 1;
          lpHi += l.hi * (nz - lpHi);
          var x = lpHi;
          if (l.lo > 0) {
            lpLo += l.lo * (nz - lpLo);
            x = lpHi - lpLo;
          }
          v = v * (1 - l.noise) + x * 2.6 * l.noise;
        }
        var env = exp(-l.decay * p);
        env *= t < l.attack ? t / l.attack : 1.0;
        if (l.am > 0) {
          env *= 1 -
              l.am +
              l.am * (0.5 + 0.25 * sin(2 * pi * 7 * t + ph1) +
                  0.25 * sin(2 * pi * 11.3 * t + ph2));
        }
        buf[idx] += v * env * l.vol;
      }
    }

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
    final fadeIn = (_rate * 0.003).toInt();
    final fadeOut = (_rate * 0.02).toInt();
    for (var i = 0; i < count; i++) {
      var x = buf[i];
      // محدد ناعم يمنع التشويه
      x = x / (1 + x.abs() * 0.6);
      if (i < fadeIn) x *= i / fadeIn;
      if (i > count - fadeOut) x *= (count - i) / fadeOut;
      final s = (x * 30000).clamp(-32767.0, 32767.0).toInt();
      b.setInt16(44 + i * 2, s, Endian.little);
    }
    return b.buffer.asUint8List();
  }

  // نغمة ناعمة كالجرس الخشبي: أساسي + توافقي خفيف
  static List<_Lyr> _bell(double at, double f, double dur, double vol) => [
        _Lyr(at, dur, f, vol: vol, decay: 4.5, attack: 0.008),
        _Lyr(at, dur * 0.6, f * 2.0, vol: vol * 0.25, decay: 7),
      ];

  // تصفيق جمهور: طبقة ضجيج دافئة متموجة + نقرات متفرقة فوقها
  static List<_Lyr> _applause(double at, double len, int claps, int seed) {
    final r = Random(seed);
    final out = <_Lyr>[
      // الجمهور (هدير يرتفع ثم يخفت)
      _Lyr(at, len, 0,
          noise: 1, hi: 0.28, lo: 0.045, am: 0.55, vol: 0.5,
          attack: 0.35, decay: 2.3),
      _Lyr(at + 0.1, len - 0.1, 0,
          noise: 1, hi: 0.45, lo: 0.12, am: 0.6, vol: 0.3,
          attack: 0.5, decay: 2.6),
    ];
    for (var k = 0; k < claps; k++) {
      // الأغلب في أول الثلثين
      final u = r.nextDouble();
      final pos = u * u * 0.85 + u * 0.1;
      final loud = 1.0 - pos;
      out.add(_Lyr(
        at + 0.05 + pos * len * 0.85,
        0.035,
        0,
        noise: 1,
        hi: 0.35 + r.nextDouble() * 0.2,
        lo: 0.1,
        vol: (0.10 + r.nextDouble() * 0.2) * (0.4 + loud),
        attack: 0.0008,
        decay: 7,
      ));
    }
    return out;
  }

  static List<_Lyr> _layers(SfxKind k) {
    switch (k) {
      case SfxKind.click:
        return [
          _Lyr(0, 0.03, 1800, vol: 0.2, decay: 8),
        ];
      case SfxKind.tap:
        return [
          _Lyr(0, 0.07, 640, f1: 520, vol: 0.4, decay: 6),
        ];
      case SfxKind.tile:
        // طقطقة خشبية
        return [
          _Lyr(0, 0.06, 190, f1: 130, vol: 0.7, decay: 7),
          _Lyr(0, 0.025, 0, noise: 1, hi: 0.3, lo: 0.08, vol: 0.4, decay: 8),
        ];
      case SfxKind.flip:
        return [
          _Lyr(0, 0.07, 0,
              noise: 1, hi: 0.4, lo: 0.1, vol: 0.3, attack: 0.012, decay: 4),
        ];
      case SfxKind.good:
        return [..._bell(0, 698, 0.18, 0.35), ..._bell(0.11, 1047, 0.32, 0.4)];
      case SfxKind.bad:
        // نغمتان واطئتان ناعمتان نازلتان
        return [
          _Lyr(0, 0.16, 262, wave: 1, vol: 0.35, decay: 4),
          _Lyr(0.13, 0.26, 196, wave: 1, vol: 0.38, decay: 4),
        ];
      case SfxKind.pop:
        return [
          _Lyr(0, 0.07, 800, f1: 380, vol: 0.4, decay: 6),
        ];
      case SfxKind.send:
        // نقرة خفيفة ولطيفة
        return [
          _Lyr(0, 0.045, 1150, f1: 900, vol: 0.28, decay: 7, attack: 0.002),
          _Lyr(0, 0.02, 0,
              noise: 1, hi: 0.3, lo: 0.1, vol: 0.12, attack: 0.001, decay: 8),
        ];
      case SfxKind.pour:
        // خرير ماء: ضجيج مفلتر متموج + فقاعات
        final r = Random(21);
        final out = <_Lyr>[
          _Lyr(0, 0.45, 0,
              noise: 1, hi: 0.22, lo: 0.04, am: 0.5, vol: 0.45,
              attack: 0.05, decay: 2.0),
        ];
        for (var i = 0; i < 9; i++) {
          final f = 380 + r.nextDouble() * 420;
          out.add(_Lyr(0.03 + i * 0.04 + r.nextDouble() * 0.02,
              0.06, f, f1: f * 1.7, vol: 0.2, decay: 5));
        }
        return out;
      case SfxKind.full:
        return [
          ..._bell(0, 1047, 0.2, 0.3),
          ..._bell(0.08, 1319, 0.2, 0.3),
          ..._bell(0.16, 1568, 0.45, 0.35),
        ];
      case SfxKind.select:
        return [
          _Lyr(0, 0.05, 760, f1: 900, vol: 0.3, decay: 6),
        ];
      case SfxKind.undo:
        return [
          _Lyr(0, 0.1, 620, f1: 420, vol: 0.3, decay: 4),
        ];
      case SfxKind.round:
        return [..._bell(0, 659, 0.18, 0.35), ..._bell(0.14, 523, 0.3, 0.35)];
      case SfxKind.draw:
        return [
          ..._bell(0, 523, 0.22, 0.35),
          ..._bell(0.2, 523, 0.4, 0.35),
        ];
      case SfxKind.lose:
        // نغمات ناعمة نازلة بدون أصوات مضحكة
        return [
          _Lyr(0, 0.3, 392, wave: 1, vol: 0.35, decay: 3),
          _Lyr(0.26, 0.3, 349, wave: 1, vol: 0.35, decay: 3),
          _Lyr(0.52, 0.7, 294, f1: 262, wave: 1, vol: 0.4, decay: 2.5),
        ];
      case SfxKind.win:
        // فانفير قصير + تصفيق جمهور
        return [
          ..._bell(0, 523, 0.16, 0.38),
          ..._bell(0.13, 659, 0.16, 0.38),
          ..._bell(0.26, 784, 0.16, 0.38),
          ..._bell(0.39, 1047, 0.55, 0.45),
          ..._applause(0.3, 2.3, 110, 11),
        ];
    }
  }

  // يكتب الملف مرة واحدة ثم يعيد تشغيله من الذاكرة المؤقتة
  static Future<String?> _file(SfxKind k) async {
    final have = _files[k];
    if (have != null) return have;
    try {
      final data = _cache.putIfAbsent(k, () => _mix(_layers(k)));
      final f = File('${Directory.systemTemp.path}/sfx2_${k.name}.wav');
      await f.writeAsBytes(data, flush: true);
      _files[k] = f.path;
      return f.path;
    } catch (_) {
      return null;
    }
  }

  static Future<void> play(SfxKind k) async {
    if (!enabled) return;
    try {
      final p = _players.putIfAbsent(k, () => AudioPlayer());
      final path = await _file(k);
      if (path != null) {
        await p.stop();
        await p.play(DeviceFileSource(path), volume: 1.0);
      } else {
        final data = _cache.putIfAbsent(k, () => _mix(_layers(k)));
        await p.play(BytesSource(data), volume: 1.0);
      }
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
