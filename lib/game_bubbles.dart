part of 'main.dart';

// ---------------------- قاذفة الكرات الملونة ----------------------
const List<Color> _kBubbleColors = [
  Color(0xFFFF4D5E), // احمر
  Color(0xFF3AA0FF), // ازرق
  Color(0xFF3DDC84), // اخضر
  Color(0xFFFFC83D), // اصفر
  Color(0xFFB65CFF), // بنفسجي
];

class _Fx {
  Offset p;
  Color c;
  double t = 0; // 0..1
  _Fx(this.p, this.c);
}

class BubbleShooterScreen extends StatefulWidget {
  const BubbleShooterScreen({super.key});
  @override
  State<BubbleShooterScreen> createState() => _BubbleShooterScreenState();
}

class _BubbleShooterScreenState extends State<BubbleShooterScreen>
    with SingleTickerProviderStateMixin {
  static const int cols = 9;
  static const int startRows = 5;
  static final double _h3 = sqrt(3);

  late final AnimationController _ticker;
  final Stopwatch _sw = Stopwatch();
  final ValueNotifier<int> _tick = ValueNotifier(0);
  Duration _last = Duration.zero;

  List<List<int>> _grid = [];
  int _par = 0; // لتبديل ازاحة الصفوف عند اضافة صف جديد
  int _score = 0, _best = 0, _shots = 0;
  int _cur = 0, _next = 0;
  bool _moving = false, _over = false;
  Offset _pos = Offset.zero, _vel = Offset.zero;
  double _aim = -pi / 2;
  final List<_Fx> _fx = [];

  double _w = 0, _h = 0, _r = 10;
  int _maxRows = 10;

  Offset get _shooter => Offset(_w / 2, _h - _r * 2.2);

  @override
  void initState() {
    super.initState();
    _sw.start();
    _ticker = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )
      ..addListener(() => _onTick(_sw.elapsed))
      ..repeat();
    GameStore.getInt('bubble_best').then((v) {
      if (mounted) setState(() => _best = v);
    });
    _reset();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _tick.dispose();
    super.dispose();
  }

  int _rc() => _mpRng.nextInt(_kBubbleColors.length);

  List<int> _row() => List.generate(cols, (_) => _rc());

  void _reset() {
    _grid = [
      for (var i = 0; i < 16; i++) i < startRows ? _row() : List.filled(cols, -1)
    ];
    _par = 0;
    _score = 0;
    _shots = 0;
    _over = false;
    _moving = false;
    _cur = _rc();
    _next = _rc();
    _fx.clear();
  }

  bool _shifted(int row) => (row + _par) % 2 == 1;

  Offset _center(int row, int col) => Offset(
        _r * (1 + 2 * col + (_shifted(row) ? 1 : 0)),
        _r + row * _r * _h3,
      );

  List<List<int>> _nbrs(int row, int col) {
    final s = _shifted(row);
    final d = s ? 0 : -1;
    final res = <List<int>>[
      [row, col - 1],
      [row, col + 1],
      [row - 1, col + d],
      [row - 1, col + d + 1],
      [row + 1, col + d],
      [row + 1, col + d + 1],
    ];
    return res
        .where((p) =>
            p[0] >= 0 && p[0] < _grid.length && p[1] >= 0 && p[1] < cols)
        .toList();
  }

  // ---- تحكم ----
  void _aimAt(Offset p) {
    final s = _shooter;
    final dx = p.dx - s.dx, dy = p.dy - s.dy;
    if (dy > -_r) return;
    var a = atan2(dy, dx);
    a = a.clamp(-pi + 0.2, -0.2).toDouble();
    setState(() => _aim = a);
  }

  void _shoot() {
    if (_moving || _over) return;
    Sfx.play(SfxKind.tap);
    final speed = _w * 2.4;
    _moving = true;
    _pos = _shooter;
    _vel = Offset(cos(_aim) * speed, sin(_aim) * speed);
  }

  // ---- حلقة اللعب ----
  void _onTick(Duration el) {
    final dt = ((el - _last).inMicroseconds / 1e6).clamp(0.0, 0.05).toDouble();
    _last = el;
    var changed = false;
    if (_moving) {
      var left = dt;
      final maxStep = _r * 0.4 / max(_vel.distance, 1.0);
      while (left > 0 && _moving) {
        final st = min(left, max(maxStep, 0.001));
        left -= st;
        _pos += _vel * st;
        if (_pos.dx < _r) {
          _pos = Offset(_r, _pos.dy);
          _vel = Offset(-_vel.dx, _vel.dy);
        } else if (_pos.dx > _w - _r) {
          _pos = Offset(_w - _r, _pos.dy);
          _vel = Offset(-_vel.dx, _vel.dy);
        }
        if (_pos.dy <= _r || _hit()) {
          _land();
        }
      }
      changed = true;
    }
    if (_fx.isNotEmpty) {
      for (final f in _fx) {
        f.t += dt / 0.35;
      }
      _fx.removeWhere((f) => f.t >= 1);
      changed = true;
    }
    if (changed) _tick.value++;
  }

  bool _hit() {
    for (var r = 0; r < _grid.length; r++) {
      for (var c = 0; c < cols; c++) {
        if (_grid[r][c] < 0) continue;
        if ((_center(r, c) - _pos).distance < _r * 1.8) return true;
      }
    }
    return false;
  }

  void _land() {
    _moving = false;
    // اقرب خلية فارغة
    var br = 0, bc = 0;
    var bd = double.infinity;
    for (var r = 0; r < _grid.length; r++) {
      for (var c = 0; c < cols; c++) {
        if (_grid[r][c] >= 0) continue;
        final d = (_center(r, c) - _pos).distance;
        if (d < bd) {
          bd = d;
          br = r;
          bc = c;
        }
      }
    }
    _grid[br][bc] = _cur;
    final popped = _pop(br, bc);
    if (popped >= 3) {
      _shots = 0;
    } else {
      _shots++;
      if (_shots >= 6) {
        _shots = 0;
        _addRow();
      }
    }
    _cur = _next;
    _next = _rc();
    // الغاء الالوان غير الموجودة حتى لا تتعطل اللعبة
    final present = <int>{};
    for (final row in _grid) {
      for (final v in row) {
        if (v >= 0) present.add(v);
      }
    }
    if (present.isEmpty) {
      _score += 200;
      for (var i = 0; i < startRows; i++) {
        _grid[i] = _row();
      }
    } else if (!present.contains(_cur)) {
      _cur = present.elementAt(_mpRng.nextInt(present.length));
    }
    _checkLose();
    if (mounted) setState(() {});
  }

  int _pop(int row, int col) {
    final color = _grid[row][col];
    final seen = <int>{row * 100 + col};
    final q = [<int>[row, col]];
    for (var i = 0; i < q.length; i++) {
      for (final n in _nbrs(q[i][0], q[i][1])) {
        final k = n[0] * 100 + n[1];
        if (!seen.contains(k) && _grid[n[0]][n[1]] == color) {
          seen.add(k);
          q.add(n);
        }
      }
    }
    if (q.length < 3) return q.length;
    for (final p in q) {
      _fx.add(_Fx(_center(p[0], p[1]), _kBubbleColors[color]));
      _grid[p[0]][p[1]] = -1;
    }
    _score += q.length * 10;
    Sfx.play(SfxKind.pop);
    // الكرات المعلقة تسقط
    final keep = <int>{};
    final qq = <List<int>>[];
    for (var c = 0; c < cols; c++) {
      if (_grid[0][c] >= 0) {
        keep.add(c);
        qq.add([0, c]);
      }
    }
    for (var i = 0; i < qq.length; i++) {
      for (final n in _nbrs(qq[i][0], qq[i][1])) {
        final k = n[0] * 100 + n[1];
        if (!keep.contains(k) && _grid[n[0]][n[1]] >= 0) {
          keep.add(k);
          qq.add(n);
        }
      }
    }
    var fell = 0;
    for (var r = 0; r < _grid.length; r++) {
      for (var c = 0; c < cols; c++) {
        if (_grid[r][c] >= 0 && !keep.contains(r * 100 + c)) {
          _fx.add(_Fx(_center(r, c), _kBubbleColors[_grid[r][c]]));
          _grid[r][c] = -1;
          fell++;
        }
      }
    }
    if (fell > 0) {
      _score += fell * 20;
      Sfx.play(SfxKind.good);
    }
    return q.length;
  }

  void _addRow() {
    _grid.insert(0, _row());
    _grid.removeLast();
    _par ^= 1;
  }

  void _checkLose() {
    for (var r = _maxRows - 1; r < _grid.length; r++) {
      if (_grid[r].any((v) => v >= 0)) {
        _over = true;
        Sfx.play(SfxKind.lose);
        if (_score > _best) {
          _best = _score;
          GameStore.setInt('bubble_best', _best);
        }
        return;
      }
    }
  }

  Widget _stat(String t, String v) => Expanded(
        child: GlassCard(
          padding: const EdgeInsets.symmetric(vertical: 8),
          radius: 16,
          child: Column(children: [
            Text(v,
                style: const TextStyle(
                    color: kGoldLight,
                    fontSize: 18,
                    fontWeight: FontWeight.bold)),
            Text(t,
                style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      title: 'قاذفة الكرات',
      actions: const [SfxToggle()],
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Row(children: [
            _stat('النقاط', '$_score'),
            const SizedBox(width: 8),
            _stat('الافضل', '$_best'),
            const SizedBox(width: 8),
            _stat('الصف الجديد', '${6 - _shots}'),
          ]),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: LayoutBuilder(builder: (ctx, c) {
              _w = c.maxWidth;
              _h = c.maxHeight;
              _r = _w / (2 * cols + 1);
              _maxRows = max(6, ((_h - _r * 5) / (_r * _h3)).floor());
              return ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (d) => _aimAt(d.localPosition),
                  onPanEnd: (_) => _shoot(),
                  onTapUp: (d) {
                    _aimAt(d.localPosition);
                    _shoot();
                  },
                  child: Stack(children: [
                    Positioned.fill(
                      child: CustomPaint(painter: _BubblePainter(this, _tick)),
                    ),
                    if (_over)
                      Center(
                        child: GlassCard(
                          padding: const EdgeInsets.all(20),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            glowCircle('💥', size: 80),
                            const SizedBox(height: 8),
                            const Text('انتهت اللعبة',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold)),
                            Text('نقاطك: $_score',
                                style: const TextStyle(color: Colors.white70)),
                            const SizedBox(height: 12),
                            goldButton('العب مرة ثانية',
                                () => setState(_reset),
                                icon: Icons.replay),
                          ]),
                        ),
                      ),
                  ]),
                ),
              );
            }),
          ),
        ),
      ]),
    );
  }
}

class _BubblePainter extends CustomPainter {
  final _BubbleShooterScreenState s;
  _BubblePainter(this.s, Listenable l) : super(repaint: l);

  void _ball(Canvas c, Offset o, double r, Color col, {double scale = 1}) {
    final rr = r * 0.94 * scale;
    c.drawCircle(o + Offset(0, rr * 0.18), rr,
        Paint()..color = Colors.black38..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    c.drawCircle(
      o,
      rr,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.45),
          radius: 1.0,
          colors: [
            Color.lerp(col, Colors.white, 0.65)!,
            col,
            Color.lerp(col, Colors.black, 0.45)!,
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(Rect.fromCircle(center: o, radius: rr)),
    );
    c.drawCircle(o + Offset(-rr * 0.3, -rr * 0.35), rr * 0.2,
        Paint()..color = Colors.white.withOpacity(0.75));
  }

  @override
  void paint(Canvas c, Size size) {
    final r = s._r;
    c.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0E2A6E), Color(0xFF061440)],
        ).createShader(Offset.zero & size),
    );
    // خط الخطر
    final dy = r + (s._maxRows - 1) * r * sqrt(3) - r;
    c.drawLine(Offset(0, dy), Offset(size.width, dy),
        Paint()..color = kCoral.withOpacity(0.5)..strokeWidth = 1.5);

    for (var row = 0; row < s._grid.length; row++) {
      for (var col = 0; col < _BubbleShooterScreenState.cols; col++) {
        final v = s._grid[row][col];
        if (v < 0) continue;
        _ball(c, s._center(row, col), r, _kBubbleColors[v]);
      }
    }
    for (final f in s._fx) {
      _ball(c, f.p, r, f.c, scale: 1 + f.t * 0.6);
      c.drawCircle(
        f.p,
        r * (1 + f.t * 1.4),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white.withOpacity(1 - f.t),
      );
    }
    // خط التصويب
    if (!s._moving && !s._over) {
      final o = s._shooter;
      for (var i = 1; i <= 9; i++) {
        final d = i * r * 1.8;
        c.drawCircle(
          Offset(o.dx + cos(s._aim) * d, o.dy + sin(s._aim) * d),
          r * 0.16,
          Paint()..color = Colors.white.withOpacity(0.7 - i * 0.06),
        );
      }
    }
    // القاذفة
    final o = s._shooter;
    c.drawCircle(
        o,
        r * 1.5,
        Paint()
          ..shader = kGoldGradient
              .createShader(Rect.fromCircle(center: o, radius: r * 1.5)));
    c.drawCircle(o, r * 1.2, Paint()..color = const Color(0xFF0A1B52));
    if (!s._moving) _ball(c, o, r, _kBubbleColors[s._cur]);
    // الكرة التالية
    final n = Offset(o.dx - r * 4, o.dy + r * 0.2);
    _ball(c, n, r * 0.75, _kBubbleColors[s._next]);
    if (s._moving) _ball(c, s._pos, r, _kBubbleColors[s._cur]);
  }

  @override
  bool shouldRepaint(covariant _BubblePainter old) => true;
}
