part of 'main.dart';

// ===================== السلم والثعبان =====================
class SnakesLogic {
  static const Map<int, int> ladders = {
    4: 25, 13: 46, 33: 49, 42: 63, 50: 69, 62: 81, 74: 92,
  };
  static const Map<int, int> snakes = {
    27: 5, 40: 3, 43: 18, 54: 31, 66: 45, 76: 58, 89: 53, 99: 41,
  };

  static Offset cellCenter(int cell, double s) {
    final p = s * 0.06;
    final cs = (s - 2 * p) / 10;
    final i = cell - 1;
    final r = i ~/ 10;
    final col = r.isEven ? i % 10 : 9 - (i % 10);
    final x = p + col * cs + cs / 2;
    final y = s - p - (r * cs + cs / 2);
    return Offset(x, y);
  }
}

class SnakesScreen extends StatefulWidget {
  final Map? challenge;
  final String oppNumber;
  final String oppName;
  const SnakesScreen({
    super.key,
    this.challenge,
    this.oppNumber = '',
    this.oppName = 'الكمبيوتر',
  });
  @override
  State<SnakesScreen> createState() => _SnakesScreenState();
}

class _SnakesScreenState extends State<SnakesScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _diceC = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  Map<String, int> _pos = {};
  String _turn = '';
  int _dice = 1;
  bool _rolling = false;
  bool _busy = false;
  bool _over = false;
  String _winner = '';
  Timer? _poll;

  bool get _online => widget.challenge != null;
  String get _me => _online ? LocalStore.personalNumber : 'me';
  String get _opp => _online ? widget.oppNumber : 'cpu';
  String get _myName => LocalStore.name.trim().isEmpty ? 'أنت' : LocalStore.name.trim();
  String get _oppName => _online ? widget.oppName : 'الكمبيوتر';
  bool get _myTurn => !_over && !_busy && !_rolling && _turn == _me;

  @override
  void initState() {
    super.initState();
    if (_online) {
      _apply(widget.challenge!, first: true);
      _poll = Timer.periodic(
          const Duration(milliseconds: 1500), (_) => _pollRemote());
    } else {
      _pos = {'me': 1, 'cpu': 1};
      _turn = 'me';
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _diceC.dispose();
    super.dispose();
  }

  // ---- اونلاين ----
  void _apply(Map c, {bool first = false}) {
    if (_busy || _rolling) return;
    final gdRaw = c['game_data'];
    final gd = gdRaw is Map ? Map<String, dynamic>.from(gdRaw) : <String, dynamic>{};
    final chNum = '${c['challenger_number'] ?? ''}';
    final cdNum = '${c['challenged_number'] ?? ''}';
    final a = int.tryParse('${gd['a'] ?? 1}') ?? 1;
    final b = int.tryParse('${gd['b'] ?? 1}') ?? 1;
    final fin = '${c['status']}' == 'finished';
    final w = '${c['winner_number'] ?? ''}';
    setState(() {
      _pos[chNum] = a;
      _pos[cdNum] = b;
      _turn = '${c['current_turn'] ?? ''}';
      if (fin && !_over) {
        _over = true;
        _winner = w;
        Sfx.play(w == _me ? SfxKind.win : SfxKind.lose);
        _poll?.cancel();
      }
    });
  }

  Future<void> _pollRemote() async {
    if (_busy || _rolling || _over) return;
    try {
      final c = await Challenges.get(widget.challenge!['id']);
      if (c != null && mounted) _apply(c);
    } catch (_) {}
  }

  Map<String, dynamic> _toMap() =>
      {'a': _pos[challengerNum] ?? 1, 'b': _pos[challengedNum] ?? 1};

  String get challengerNum =>
      _online ? '${widget.challenge!['challenger_number'] ?? ''}' : 'me';
  String get challengedNum =>
      _online ? '${widget.challenge!['challenged_number'] ?? ''}' : 'cpu';

  Future<void> _push() async {
    if (!_online) return;
    final body = <String, dynamic>{
      'game_data': _toMap(),
      'current_turn': _turn,
    };
    if (_over) {
      body['status'] = 'finished';
      body['winner_number'] = _winner;
      body['finished_at'] = DateTime.now().toUtc().toIso8601String();
    }
    try {
      await Challenges.patch(widget.challenge!['id'], body);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر ارسال الحركة، تاكد من الاتصال')),
        );
      }
    }
    if (_over) _poll?.cancel();
  }

  // ---- منطق اللعب ----
  Future<void> _roll() async {
    if (!_myTurn) return;
    _rolling = true;
    _busy = true;
    Sfx.play(SfxKind.flip);
    _diceC.forward(from: 0);
    final sw = Stopwatch()..start();
    while (sw.elapsedMilliseconds < 800) {
      if (!mounted) return;
      setState(() => _dice = 1 + Random().nextInt(6));
      await Future.delayed(const Duration(milliseconds: 75));
    }
    sw.stop();
    final v = 1 + Random().nextInt(6);
    if (!mounted) return;
    setState(() {
      _dice = v;
      _rolling = false;
    });
    await _move(_turn, v);
    if (!_online && mounted && !_over) {
      await Future.delayed(const Duration(milliseconds: 900));
      if (!mounted) return;
      await _rollCpu();
    }
  }

  Future<void> _rollCpu() async {
    _busy = true;
    Sfx.play(SfxKind.flip);
    _diceC.forward(from: 0);
    final sw = Stopwatch()..start();
    while (sw.elapsedMilliseconds < 800) {
      if (!mounted) return;
      setState(() => _dice = 1 + Random().nextInt(6));
      await Future.delayed(const Duration(milliseconds: 75));
    }
    sw.stop();
    if (!mounted) return;
    setState(() => _dice = 1 + Random().nextInt(6));
    await _move('cpu', _dice);
  }

  Future<void> _move(String who, int v) async {
    int from = _pos[who] ?? 1;
    int target = from + v;
    if (target > 100) target = from;
    for (int c = from + 1; c <= target; c++) {
      if (!mounted) return;
      setState(() => _pos[who] = c);
      Sfx.play(SfxKind.tile);
      await Future.delayed(const Duration(milliseconds: 170));
    }
    final cur = _pos[who] ?? 1;
    final up = SnakesLogic.ladders[cur];
    final dn = SnakesLogic.snakes[cur];
    if (up != null) {
      await Future.delayed(const Duration(milliseconds: 380));
      if (!mounted) return;
      setState(() => _pos[who] = up);
      Sfx.play(SfxKind.good);
      await Future.delayed(const Duration(milliseconds: 420));
    } else if (dn != null) {
      await Future.delayed(const Duration(milliseconds: 380));
      if (!mounted) return;
      setState(() => _pos[who] = dn);
      Sfx.play(SfxKind.bad);
      await Future.delayed(const Duration(milliseconds: 420));
    }
    if (!mounted) return;
    if ((_pos[who] ?? 1) >= 100) {
      setState(() {
        _over = true;
        _winner = who;
      });
      Sfx.play(who == _me ? SfxKind.win : SfxKind.lose);
      _poll?.cancel();
      await _push();
      _busy = false;
      return;
    }
    setState(() => _turn = who == _me ? _opp : _me);
    await _push();
    _busy = false;
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _confirmLeave() async {
    if (!_online) {
      Navigator.pop(context);
      return;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('الانسحاب من اللعبة؟'),
        content: const Text('اذا انسحبت سيفوز صديقك.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('كمّل')),
          ElevatedButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('انسحب')),
        ],
      ),
    );
    if (leave == true) {
      try {
        await ApiClient.rpc('iq_game_forfeit', {
          'p_token': LocalStore.token,
          'p_challenge':
              int.tryParse('${widget.challenge!['id']}') ?? widget.challenge!['id'],
        });
      } catch (_) {
        try {
          await Challenges.patch(widget.challenge!['id'], {
            'status': 'finished',
            'winner_number': widget.oppNumber,
            'finished_at': DateTime.now().toUtc().toIso8601String(),
          });
        } catch (_) {}
      }
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: GameScaffold(
        title: _online ? 'السلم والثعبان ضد $_oppName' : 'السلم والثعبان',
        child: SafeArea(
          child: Column(
            children: [
              _playersBar(),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: LayoutBuilder(
                    builder: (c, box) {
                      final s = box.biggest.shortestSide;
                      return Center(
                        child: SizedBox(
                          width: s,
                          height: s,
                          child: _board(),
                        ),
                      );
                    },
                  ),
                ),
              ),
              _diceBar(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _playersBar() {
    Widget chip(String name, String key, List<Color> cols) {
      final active = _turn == key && !_over;
      return Expanded(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [
              cols[0].withOpacity(active ? 0.45 : 0.15),
              cols[1].withOpacity(active ? 0.30 : 0.08),
            ]),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: active ? Colors.white : cols[0].withOpacity(0.4),
              width: active ? 1.6 : 1,
            ),
            boxShadow: active
                ? [BoxShadow(color: cols[0].withOpacity(0.45), blurRadius: 14)]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(active ? Icons.emoji_events : Icons.person,
                  color: Colors.white, size: 16),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '$name  (${_pos[key] ?? 1})',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
      child: Row(
        children: [
          chip(_myName, _me, const [Color(0xFFFFD76A), Color(0xFFC9890F)]),
          const SizedBox(width: 10),
          chip(_oppName, _opp, const [Color(0xFF9DB8FF), Color(0xFF2C4FB8)]),
        ],
      ),
    );
  }

  Widget _board() {
    return LayoutBuilder(
      builder: (c, box) {
        final s = box.biggest.width;
        return Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(painter: _SnakesBoardPainter()),
            ..._pos.entries.map((e) {
              final ctr = SnakesLogic.cellCenter(e.value, s);
              final me = e.key == _me;
              final size = s * 0.078;
              final jitter = me ? -1.0 : 1.0;
              return AnimatedPositioned(
                key: ValueKey('${e.key}${e.value}'),
                duration: const Duration(milliseconds: 190),
                curve: Curves.easeOutCubic,
                left: ctr.dx - size / 2 + jitter * s * 0.014,
                top: ctr.dy - size / 2 + (me ? -s * 0.010 : s * 0.014),
                child: _pawn(me, size),
              );
            }),
            if (_over)
              const Positioned.fill(child: ConfettiBurst()),
          ],
        );
      },
    );
  }

  Widget _pawn(bool mine, double size) {
    final cols = mine
        ? const [Color(0xFFFFE08A), Color(0xFFC9890F)]
        : const [Color(0xFFB4C8FF), Color(0xFF2C4FB8)];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.35, -0.4),
          radius: 0.95,
          colors: [cols[0], cols[1]],
        ),
        border: Border.all(color: Colors.white.withOpacity(0.9), width: size * 0.06),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.5),
            blurRadius: size * 0.25,
            offset: Offset(0, size * 0.14),
          ),
          BoxShadow(
            color: (mine ? const Color(0xFFFFC93C) : const Color(0xFF5C7CFF))
                .withOpacity(0.55),
            blurRadius: size * 0.35,
          ),
        ],
      ),
      child: Icon(
        mine ? Icons.star_rounded : Icons.sports_esports,
        color: Colors.white,
        size: size * 0.52,
      ),
    );
  }

  Widget _diceBar() {
    final status = _over
        ? (_winner == 'draw'
            ? 'تعادل!'
            : (_winner == _me ? 'فزت! 🎉' : 'فاز $_oppName'))
        : (_turn == _me
            ? (_rolling ? 'النرد يدور...' : 'دورك — ارمِ النرد!')
            : 'دور $_oppName...');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      child: Column(
        children: [
          Text(status,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedBuilder(
                animation: _diceC,
                builder: (c, w) {
                  final ang = _diceC.value * 3.14 * 2;
                  final sc = 1.0 + 0.12 * (1 - _diceC.value);
                  return Transform.rotate(
                    angle: _rolling ? ang : 0,
                    child: Transform.scale(scale: _rolling ? sc : 1.0, child: w),
                  );
                },
                child: _diceFace(),
              ),
              const SizedBox(width: 18),
              ElevatedButton(
                onPressed: _myTurn ? _roll : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _myTurn
                      ? const Color(0xFFC9890F)
                      : Colors.white.withOpacity(0.08),
                  disabledBackgroundColor: Colors.white.withOpacity(0.08),
                  foregroundColor:
                      _myTurn ? const Color(0xFF221A00) : Colors.white70,
                  disabledForegroundColor: Colors.white70,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 26, vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18)),
                  elevation: _myTurn ? 6 : 0,
                ),
                child: Text(
                  _over ? 'انتهت اللعبة' : 'ارمِ النرد 🎲',
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _diceFace() {
    return Container(
      width: 62,
      height: 62,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFFFF), Color(0xFFD8DEEA), Color(0xFFAAB3C8)],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF7A8299), width: 1.5),
        boxShadow: const [
          BoxShadow(
              color: Colors.black45, blurRadius: 10, offset: Offset(0, 5)),
        ],
      ),
      child: CustomPaint(painter: _DiceDotsPainter(_dice)),
    );
  }
}

// ---- رسم النقاط على النرد ----
class _DiceDotsPainter extends CustomPainter {
  final int v;
  _DiceDotsPainter(this.v);

  @override
  void paint(Canvas canvas, Size size) {
    const dot = Color(0xFF232A3E);
    final r = size.width * 0.075;
    final paint = Paint()..color = dot;
    final hl = Paint()..color = Colors.white.withOpacity(0.6);

    Offset pt(double fx, double fy) =>
        Offset(size.width * fx, size.height * fy);
    void dot2(Offset c) {
      canvas.drawCircle(c + const Offset(0.8, 1.2), r, hl);
      canvas.drawCircle(c, r, paint);
    }

    final c = pt(0.5, 0.5);
    final positions = <Offset>[];
    if (v == 1) {
      positions.add(c);
    } else if (v == 2) {
      positions.addAll([pt(0.28, 0.28), pt(0.72, 0.72)]);
    } else if (v == 3) {
      positions.addAll([pt(0.25, 0.25), c, pt(0.75, 0.75)]);
    } else if (v == 4) {
      positions.addAll([
        pt(0.28, 0.28), pt(0.72, 0.28), pt(0.28, 0.72), pt(0.72, 0.72),
      ]);
    } else if (v == 5) {
      positions.addAll([
        pt(0.26, 0.26), pt(0.74, 0.26), c, pt(0.26, 0.74), pt(0.74, 0.74),
      ]);
    } else {
      positions.addAll([
        pt(0.28, 0.24), pt(0.28, 0.5), pt(0.28, 0.76),
        pt(0.72, 0.24), pt(0.72, 0.5), pt(0.72, 0.76),
      ]);
    }
    for (final p in positions) {
      dot2(p);
    }
  }

  @override
  bool shouldRepaint(covariant _DiceDotsPainter old) => old.v != v;
}

// ---- رسم اللوحة كاملة: الاطار + المربعات + السلالم + الثعابين ----
class _SnakesBoardPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final p = s * 0.06;
    final cs = (s - 2 * p) / 10;

    // ظل خارجي + اطار ذهبي ثلاثي الابعاد
    final frame = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, s, s), Radius.circular(s * 0.045));
    canvas.drawRRect(
      frame,
      Paint()
        ..color = Colors.black.withOpacity(0.5)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.02),
    );
    final gold = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: const [
          Color(0xFFFFE9A8),
          Color(0xFFD4A93C),
          Color(0xFF9A7318),
          Color(0xFFFFDF8E),
        ],
      ).createShader(Rect.fromLTWH(0, 0, s, s));
    canvas.drawRRect(frame, gold);
    // حافة سفلية داكنة لعمق الابعاد
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromLTWH(s * 0.015, s * 0.985 - s * 0.02, s * 0.97, s * 0.02),
          const Radius.circular(8)),
      Paint()..color = const Color(0xFF6B5210),
    );

    // قاعدة داكنة داخلية
    final inner = RRect.fromRectAndRadius(
        Rect.fromLTWH(p * 0.55, p * 0.55, s - p * 1.1, s - p * 1.1),
        Radius.circular(s * 0.03));
    canvas.drawRRect(inner, Paint()..color = const Color(0xFF0E2158));

    // المربعات المئة
    for (int cell = 1; cell <= 100; cell++) {
      final ctr = SnakesLogic.cellCenter(cell, s);
      final i = cell - 1;
      final r = i ~/ 10;
      final col = r.isEven ? i % 10 : 9 - (i % 10);
      final even = (r + col).isEven;
      final List<Color> cols = even
          ? const [Color(0xFF52E0B2), Color(0xFF159A73)]
          : const [Color(0xFF6FA8FF), Color(0xFF2F5FD8)];
      final rect = Rect.fromCenter(
          center: ctr, width: cs * 0.9, height: cs * 0.9);
      final rr = RRect.fromRectAndRadius(
          rect.shift(const Offset(0, 1.6)),
          Radius.circular(cs * 0.18));
      canvas.drawRRect(rr, Paint()..color = Colors.black.withOpacity(0.35));
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(cs * 0.18)),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: cols,
          ).createShader(rect),
      );
      // لمعة عليا
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(
                center: rect.center - Offset(0, rect.height * 0.22),
                width: rect.width * 0.82,
                height: rect.height * 0.4),
            Radius.circular(cs * 0.12)),
        Paint()..color = Colors.white.withOpacity(0.18),
      );
      // رقم المربع (زاوية المربع العلوية)
      final tp = TextPainter(
        text: TextSpan(
          text: '$cell',
          style: TextStyle(
            color: Colors.white.withOpacity(0.95),
            fontSize: cs * 0.24,
            fontWeight: FontWeight.bold,
            shadows: [
              Shadow(color: Colors.black.withOpacity(0.6), blurRadius: 3),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(ctr.dx - cs * 0.45 + 2, ctr.dy - cs * 0.45 + 1),
      );
    }

    // علامات سلالم وثعابين (بداية كل واحدة، في منتصف المربع)
    void marker(int cell, String emoji) {
      final ctr = SnakesLogic.cellCenter(cell, s);
      final tp = TextPainter(
        text: TextSpan(
            text: emoji,
            style: TextStyle(fontSize: cs * 0.52)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, ctr - Offset(tp.width / 2, tp.height / 2));
    }

    // السلالم
    for (final e in SnakesLogic.ladders.entries) {
      final a = SnakesLogic.cellCenter(e.key, s);
      final b = SnakesLogic.cellCenter(e.value, s);
      _ladder(canvas, a, b, cs * 0.17);
      marker(e.key, '🪜');
    }

    // الثعابين
    var idx = 0;
    for (final e in SnakesLogic.snakes.entries) {
      final a = SnakesLogic.cellCenter(e.key, s);
      final b = SnakesLogic.cellCenter(e.value, s);
      _snake(canvas, a, b, cs, idx);
      marker(e.key, '🐍');
      idx++;
    }
  }

  void _ladder(Canvas canvas, Offset a, Offset b, double w) {
    final d = b - a;
    final len = d.distance;
    final u = d / len;
    final perp = Offset(-u.dy, u.dx) * (w / 2);
    final rail1a = a + perp, rail1b = b + perp;
    final rail2a = a - perp, rail2b = b - perp;

    void stroke(Offset p1, Offset p2, double sw, Color color) {
      canvas.drawLine(
          p1, p2, Paint()..color = color..strokeWidth = sw..strokeCap = StrokeCap.round);
    }

    const dark = Color(0xFF7A4A12);
    const wood = Color(0xFFE8A951);
    const light = Color(0xFFFFD98A);

    for (final pr in [[rail1a, rail1b], [rail2a, rail2b]]) {
      stroke(pr[0] + const Offset(1.2, 2), pr[1] + const Offset(1.2, 2),
          w * 0.55, Colors.black.withOpacity(0.4));
      stroke(pr[0], pr[1], w * 0.55, dark);
      stroke(pr[0], pr[1], w * 0.32, wood);
      stroke(pr[0], pr[1], w * 0.10, light);
    }
    final n = (len / (w * 2.4)).floor().clamp(3, 12);
    for (int i = 1; i < n; i++) {
      final t = i / n;
      final c1 = rail1a + (rail1b - rail1a) * t;
      final c2 = rail2a + (rail2b - rail2a) * t;
      stroke(c1 + const Offset(1, 1.6), c2 + const Offset(1, 1.6), w * 0.34,
          Colors.black.withOpacity(0.4));
      stroke(c1, c2, w * 0.34, dark);
      stroke(c1, c2, w * 0.20, wood);
      stroke(c1, c2, w * 0.06, light);
    }
  }

  void _snake(Canvas canvas, Offset head, Offset tail, double cs, int idx) {
    final d = tail - head;
    final len = d.distance;
    final u = d / len;
    final perp = Offset(-u.dy, u.dx);
    final k = len * 0.22 * (idx.isEven ? 1.0 : -1.0);
    final c1 = head + d * 0.28 + perp * k;
    final c2 = head + d * 0.72 - perp * k;

    final path = Path()
      ..moveTo(head.dx, head.dy)
      ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, tail.dx, tail.dy);

    // ظل
    canvas.drawPath(
      path.shift(const Offset(2, 3)),
      Paint()
        ..color = Colors.black.withOpacity(0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = cs * 0.17
        ..strokeCap = StrokeCap.round,
    );
    // حافة داكنة
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF14532D)
        ..style = PaintingStyle.stroke
        ..strokeWidth = cs * 0.17
        ..strokeCap = StrokeCap.round,
    );
    // جسم متدرج
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: const [Color(0xFF8BEFA6), Color(0xFF2FA84F)],
        ).createShader(Rect.fromPoints(head, tail))
        ..style = PaintingStyle.stroke
        ..strokeWidth = cs * 0.115
        ..strokeCap = StrokeCap.round,
    );
    // لمعة
    canvas.drawPath(
      path.shift(Offset(-perp.dx * cs * 0.02, -perp.dy * cs * 0.02)),
      Paint()
        ..color = const Color(0xFFD8FFE4).withOpacity(0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = cs * 0.035
        ..strokeCap = StrokeCap.round,
    );
    // ذيل
    canvas.drawCircle(
        tail, cs * 0.07, Paint()..color = const Color(0xFF2FA84F));

    // الراس
    final headDir = (c1 - head) / (c1 - head).distance;
    canvas.drawCircle(head + const Offset(1.5, 2.5), cs * 0.15,
        Paint()..color = Colors.black.withOpacity(0.4));
    canvas.drawCircle(head, cs * 0.15, Paint()..color = const Color(0xFF14532D));
    final headP = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.3, -0.4),
        colors: const [Color(0xFF9BF7B4), Color(0xFF2FA84F)],
      ).createShader(Rect.fromCircle(center: head, radius: cs * 0.14));
    canvas.drawCircle(head, cs * 0.125, headP);

    // العيون
    final eyeBase = head + headDir * cs * 0.05;
    for (final sgn in [-1.0, 1.0]) {
      final ec = eyeBase + perp * sgn * cs * 0.06;
      canvas.drawCircle(ec, cs * 0.045, Paint()..color = Colors.white);
      canvas.drawCircle(ec + headDir * cs * 0.012, cs * 0.022,
          Paint()..color = const Color(0xFF111111));
    }
    // اللسان
    final t0 = head + headDir * cs * 0.14;
    final t1 = t0 + headDir * cs * 0.12;
    final tongue = Paint()
      ..color = const Color(0xFFFF4D5E)
      ..strokeWidth = cs * 0.028
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(t0, t1, tongue);
    canvas.drawLine(t1, t1 + headDir * cs * 0.05 + perp * cs * 0.04, tongue);
    canvas.drawLine(t1, t1 + headDir * cs * 0.05 - perp * cs * 0.04, tongue);
  }

  @override
  bool shouldRepaint(covariant _SnakesBoardPainter old) => false;
}
