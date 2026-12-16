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
    final p = s * 0.022;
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
  bool _animating = false;
  bool _over = false;
  String _winner = '';
  int _seq = 0;
  String? _lastMoveId;
  String? _pendingMoveId;
  int? _pendingExpectedSeq;
  Timer? _poll;

  bool get _online => widget.challenge != null;
  String get _me => _online ? LocalStore.personalNumber : 'me';
  String get _opp => _online ? widget.oppNumber : 'cpu';
  String get _myName => LocalStore.name.trim().isEmpty ? 'أنت' : LocalStore.name.trim();
  String get _oppName => _online ? widget.oppName : 'الكمبيوتر';
  bool get _myTurn =>
      !_over && !_busy && !_rolling && !_animating && _turn == _me;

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
  // الخادم وحده يرمي النرد ويحسب الحركة عبر iq_snakes_roll.
  // seq يمنع استعمال حالة قديمة، وmove_id يجعل إعادة الطلب بعد
  // انقطاع الرد آمنة من دون رمية ثانية.
  String get challengerNum =>
      _online ? '${widget.challenge!['challenger_number'] ?? ''}' : 'me';
  String get challengedNum =>
      _online ? '${widget.challenge!['challenged_number'] ?? ''}' : 'cpu';

  String _newMoveId() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return 'sn_${bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
  }

  void _applyState(Map c, Map<String, dynamic> gd, int seq, Map? last) {
    final chNum = '${c['challenger_number'] ?? ''}';
    final cdNum = '${c['challenged_number'] ?? ''}';
    final a = (int.tryParse('${gd['a'] ?? 1}') ?? 1).clamp(1, 100).toInt();
    final b = (int.tryParse('${gd['b'] ?? 1}') ?? 1).clamp(1, 100).toInt();
    final fin = '${c['status']}' == 'finished';
    final w = '${c['winner_number'] ?? ''}';
    setState(() {
      _seq = seq;
      _lastMoveId = last == null ? _lastMoveId : '${last['move_id'] ?? ''}';
      _pos[chNum] = a;
      _pos[cdNum] = b;
      _turn = '${c['current_turn'] ?? ''}';
      if (fin) {
        if (!_over) {
          Sfx.play(w == _me ? SfxKind.win : SfxKind.lose);
        }
        _over = true;
        _winner = w;
      }
    });
    if (fin) _poll?.cancel();
  }

  Future<void> _apply(Map c, {bool first = false}) async {
    if (_rolling || _animating) return;
    final gdRaw = c['game_data'];
    final gd =
        gdRaw is Map ? Map<String, dynamic>.from(gdRaw) : <String, dynamic>{};
    final seq = int.tryParse('${gd['seq'] ?? 0}') ?? 0;
    if (seq < _seq) return;
    final lastRaw = gd['last'];
    final last = lastRaw is Map ? Map<String, dynamic>.from(lastRaw) : null;

    // حرّك قطعة الخصم بصريًا فقط إذا كانت حركة واحدة جديدة وكل
    // أرقامها متسقة مع الحالة الحالية والنهائية؛ غير ذلك نزامن فورًا.
    if (!first && seq == _seq + 1 && last != null && '${last['player']}' == _opp) {
      final dice = int.tryParse('${last['dice']}') ?? 0;
      final from = int.tryParse('${last['from']}') ?? -1;
      final to = int.tryParse('${last['to']}') ?? -1;
      final a = int.tryParse('${gd['a'] ?? 1}') ?? 1;
      final b = int.tryParse('${gd['b'] ?? 1}') ?? 1;
      final finalMe = challengerNum == _me ? a : b;
      final finalOpp = challengerNum == _opp ? a : b;
      if (dice >= 1 &&
          dice <= 6 &&
          from == (_pos[_opp] ?? 1) &&
          to >= 1 &&
          to <= 100 &&
          finalOpp == to &&
          finalMe == (_pos[_me] ?? 1)) {
        _animating = true;
        _busy = true;
        if (mounted) setState(() => _dice = dice);
        try {
          await _animateMove(_opp, dice, expectedTo: to);
        } finally {
          _animating = false;
          _busy = false;
        }
        if (mounted) _applyState(c, gd, seq, last);
        return;
      }
    }

    if (mounted) _applyState(c, gd, seq, last);
  }

  Future<void> _resync() async {
    if (!_online) return;
    try {
      final c = await Challenges.get(widget.challenge!['id']);
      if (c != null && mounted) await _apply(c);
      if (_pendingMoveId != null && _pendingMoveId == _lastMoveId) {
        _pendingMoveId = null;
        _pendingExpectedSeq = null;
      }
    } catch (_) {}
  }

  Future<void> _pollRemote() async {
    if (_busy || _rolling || _animating || _over) return;
    await _resync();
  }

  void _applyServerResult(Map r) {
    final seq = int.tryParse('${r['seq'] ?? _seq}') ?? _seq;
    final a = (int.tryParse('${r['a'] ?? 1}') ?? 1).clamp(1, 100).toInt();
    final b = (int.tryParse('${r['b'] ?? 1}') ?? 1).clamp(1, 100).toInt();
    final fin = '${r['status']}' == 'finished';
    final w = '${r['winner'] ?? ''}';
    final lastRaw = r['last'];
    setState(() {
      _seq = seq;
      if (lastRaw is Map) _lastMoveId = '${lastRaw['move_id'] ?? ''}';
      _pos[challengerNum] = a;
      _pos[challengedNum] = b;
      _turn = '${r['current_turn'] ?? ''}';
      if (fin) {
        if (!_over) Sfx.play(w == _me ? SfxKind.win : SfxKind.lose);
        _over = true;
        _winner = w;
      }
    });
    if (fin) _poll?.cancel();
  }

  Future<void> _rollOnline() async {
    _busy = true;
    _pendingMoveId ??= _newMoveId();
    _pendingExpectedSeq ??= _seq;
    final moveId = _pendingMoveId!;
    final expectedSeq = _pendingExpectedSeq!;
    try {
      final rpcFuture = ApiClient.rpc('iq_snakes_roll', {
        'p_token': LocalStore.token,
        'p_challenge':
            int.tryParse('${widget.challenge!['id']}') ?? widget.challenge!['id'],
        'p_move_id': moveId,
        'p_expected_seq': expectedSeq,
      });
      await _spinDice();
      final r = await rpcFuture;
      if (!mounted) return;
      if (r is! Map || r['error'] != null || r['ok'] != true) {
        throw FormatException(r is Map ? '${r['error']}' : 'bad_rpc_result');
      }
      _pendingMoveId = null;
      _pendingExpectedSeq = null;
      final dice = int.tryParse('${r['dice']}') ?? 0;
      final to = int.tryParse('${r['to']}') ?? (_pos[_me] ?? 1);
      if (dice < 1 || dice > 6) {
        throw const FormatException('bad_dice');
      }
      setState(() => _dice = dice);
      final resultSeq = int.tryParse('${r['seq'] ?? _seq}') ?? _seq;
      final alreadyApplied = r['duplicate'] == true && resultSeq <= _seq;
      if (!alreadyApplied) {
        _animating = true;
        try {
          await _animateMove(_me, dice, expectedTo: to);
        } finally {
          _animating = false;
        }
      }
      if (mounted) _applyServerResult(Map<String, dynamic>.from(r));
    } on FormatException {
      // رفض صريح من الخادم: لا نعيد استعمال move_id نفسه لاحقًا،
      // ونعيد مزامنة الحالة المعتمدة بدل إبقاء حالة محلية.
      _pendingMoveId = null;
      _pendingExpectedSeq = null;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر رمي النرد، أعدنا مزامنة اللعبة')),
        );
      }
      _busy = false;
      await _resync();
    } catch (_) {
      // خطأ شبكة/مهلة: قد تكون الرمية نُفذت وضاع الرد، لذلك نبقي
      // move_id وexpected_seq للمحاولة التالية ثم نزامن الحالة.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('تعذر الاتصال، حاول مرة ثانية من دون رمية مكررة')),
        );
      }
      _busy = false;
      await _resync();
    } finally {
      _rolling = false;
      _animating = false;
      _busy = false;
      if (mounted) setState(() {});
    }
  }

  // ---- منطق اللعب ----
  Future<void> _spinDice() async {
    _rolling = true;
    Sfx.play(SfxKind.dice);
    _diceC.forward(from: 0);
    final sw = Stopwatch()..start();
    while (sw.elapsedMilliseconds < 800) {
      if (!mounted) return;
      setState(() => _dice = 1 + Random().nextInt(6));
      await Future.delayed(const Duration(milliseconds: 75));
    }
    sw.stop();
    if (mounted) setState(() => _rolling = false);
  }

  Future<void> _roll() async {
    if (!_myTurn) return;
    if (_online) {
      await _rollOnline();
      return;
    }
    _busy = true;
    await _spinDice();
    if (!mounted) return;
    final v = 1 + Random().nextInt(6);
    setState(() => _dice = v);
    await _animateMove(_me, v);
    _finishLocalMove(_me);
    if (mounted && !_over) {
      await Future.delayed(const Duration(milliseconds: 900));
      if (!mounted) return;
      await _rollCpu();
    }
  }

  Future<void> _rollCpu() async {
    _busy = true;
    await _spinDice();
    if (!mounted) return;
    final v = 1 + Random().nextInt(6);
    setState(() => _dice = v);
    await _animateMove('cpu', v);
    _finishLocalMove('cpu');
  }

  // تحريك بصري فقط؛ في الأونلاين تأتي قيمة النرد والموضع النهائي
  // من الخادم، ولا تُكتب أي حالة من هنا.
  Future<void> _animateMove(String who, int v, {int? expectedTo}) async {
    final from = _pos[who] ?? 1;
    var target = from + v;
    final overshoot = target > 100;
    if (overshoot) target = from;
    for (int c = from + 1; c <= target; c++) {
      if (!mounted) return;
      setState(() => _pos[who] = c);
      Sfx.play(SfxKind.tile);
      await Future.delayed(const Duration(milliseconds: 170));
    }
    if (!overshoot) {
      final cur = _pos[who] ?? 1;
      final up = SnakesLogic.ladders[cur];
      final dn = SnakesLogic.snakes[cur];
      if (up != null) {
        await Future.delayed(const Duration(milliseconds: 380));
        if (!mounted) return;
        setState(() => _pos[who] = up);
        Sfx.play(SfxKind.climb);
        await Future.delayed(const Duration(milliseconds: 420));
      } else if (dn != null) {
        await Future.delayed(const Duration(milliseconds: 380));
        if (!mounted) return;
        setState(() => _pos[who] = dn);
        Sfx.play(SfxKind.hiss);
        await Future.delayed(const Duration(milliseconds: 420));
      }
    }
    if (mounted && expectedTo != null && (_pos[who] ?? 1) != expectedTo) {
      setState(() => _pos[who] = expectedTo.clamp(1, 100).toInt());
    }
  }

  void _finishLocalMove(String who) {
    if (!mounted) return;
    if ((_pos[who] ?? 1) >= 100) {
      setState(() {
        _over = true;
        _winner = who;
        _busy = false;
      });
      Sfx.play(who == _me ? SfxKind.win : SfxKind.lose);
      return;
    }
    setState(() {
      _turn = who == _me ? _opp : _me;
      _busy = false;
    });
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
        // الانسحاب عبر الخادم فقط، بلا رجوع للكتابة المباشرة
        final r = await ApiClient.rpc('iq_game_forfeit', {
          'p_token': LocalStore.token,
          'p_challenge':
              int.tryParse('${widget.challenge!['id']}') ?? widget.challenge!['id'],
        });
        if (r is Map && r['error'] != null) {
          throw FormatException('${r['error']}');
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذر الانسحاب، تأكد من الاتصال')),
          );
        }
        return;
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
              Tooltip(
                message: _over
                    ? 'انتهت اللعبة'
                    : (_myTurn ? 'ارمِ النرد' : 'بانتظار دورك'),
                child: MergeSemantics(
                  child: Semantics(
                    button: true,
                    enabled: _myTurn,
                    label: _over ? 'انتهت اللعبة' : 'زر رمي النرد',
                    child: ElevatedButton(
                      onPressed: _myTurn ? _roll : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _myTurn
                            ? const Color(0xFFC9890F)
                            : Colors.white.withOpacity(0.08),
                        disabledBackgroundColor:
                            Colors.white.withOpacity(0.08),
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
                  ),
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
    final p = s * 0.022;
    final cs = (s - 2 * p) / 10;

    // ظل خارجي + اطار ذهبي ثلاثي الابعاد
    final frame = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, s, s), Radius.circular(s * 0.035));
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

    // المربعات المئة (كبيرة وواضحة)
    for (int cell = 1; cell <= 100; cell++) {
      final ctr = SnakesLogic.cellCenter(cell, s);
      final i = cell - 1;
      final r = i ~/ 10;
      final col = r.isEven ? i % 10 : 9 - (i % 10);
      final even = (r + col).isEven;
      final List<Color> cols = even
          ? const [Color(0xFF63F2C0), Color(0xFF0FA57C)]
          : const [Color(0xFF7FB5FF), Color(0xFF2A5CE0)];
      final rect = Rect.fromCenter(
          center: ctr, width: cs * 0.995, height: cs * 0.995);
      final rad = Radius.circular(cs * 0.16);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            rect.shift(const Offset(0, 1.8)), rad),
        Paint()..color = Colors.black.withOpacity(0.35),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, rad),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: cols,
          ).createShader(rect),
      );
      // حلقة تمييز لبداية السلم (ذهبية) وبداية الافعى (حمراء)
      if (SnakesLogic.ladders.containsKey(cell)) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect.deflate(cs * 0.035), rad),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = cs * 0.06
            ..color = const Color(0xFFFFD54A),
        );
      } else if (SnakesLogic.snakes.containsKey(cell)) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect.deflate(cs * 0.035), rad),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = cs * 0.06
            ..color = const Color(0xFFFF6B5E),
        );
      }
      // لمعة عليا
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(
                center: rect.center - Offset(0, rect.height * 0.26),
                width: rect.width * 0.86,
                height: rect.height * 0.34),
            Radius.circular(cs * 0.10)),
        Paint()..color = Colors.white.withOpacity(0.22),
      );
      // رقم المربع (كبير وواضح بزاوية المربع)
      final tp = TextPainter(
        text: TextSpan(
          text: '$cell',
          style: TextStyle(
            color: Colors.white,
            fontSize: cs * 0.38,
            fontWeight: FontWeight.w900,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final npos = Offset(ctr.dx - cs * 0.49, ctr.dy - cs * 0.49);
      // حدود داكنة حول الرقم ليقرأ فوق اي لون
      final darkTp = TextPainter(
        text: TextSpan(
          text: '$cell',
          style: TextStyle(
            color: const Color(0xFF082038).withOpacity(0.85),
            fontSize: cs * 0.38,
            fontWeight: FontWeight.w900,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      for (final off in const [
        Offset(-1.2, 0), Offset(1.2, 0), Offset(0, -1.2), Offset(0, 1.2),
        Offset(-1, -1), Offset(1, 1), Offset(-1, 1), Offset(1, -1),
      ]) {
        darkTp.paint(canvas, npos + off);
      }
      tp.paint(canvas, npos);
    }

    // السلالم
    for (final e in SnakesLogic.ladders.entries) {
      final a = SnakesLogic.cellCenter(e.key, s);
      final b = SnakesLogic.cellCenter(e.value, s);
      _ladder(canvas, a, b, cs * 0.26);
    }

    // الافاعي (كل وافع بحجم ولون مختلف)
    var idx = 0;
    for (final e in SnakesLogic.snakes.entries) {
      final a = SnakesLogic.cellCenter(e.key, s);
      final b = SnakesLogic.cellCenter(e.value, s);
      _snake(canvas, a, b, cs, idx);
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

    const dark = Color(0xFF5A3608);
    const wood = Color(0xFFF0B45A);
    const light = Color(0xFFFFE2A8);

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

  // كل وافع بلون مختلف: داكن، اساسي، فاتح
  static const List<List<Color>> _snakePalettes = [
    [Color(0xFF0E7A4B), Color(0xFF35C77B), Color(0xFFC9F9DC)],
    [Color(0xFF8F1526), Color(0xFFE85D4A), Color(0xFFFFD0B8)],
    [Color(0xFF4A1E86), Color(0xFF9B5DE5), Color(0xFFE8D5FF)],
    [Color(0xFF8A5E06), Color(0xFFF2B33D), Color(0xFFFFEFC0)],
    [Color(0xFF0A5E7E), Color(0xFF29B6D8), Color(0xFFCFF4FF)],
    [Color(0xFF6E3200), Color(0xFFE07B39), Color(0xFFFFDCB8)],
    [Color(0xFF93155E), Color(0xFFE5569E), Color(0xFFFFD4E8)],
    [Color(0xFF2A4A00), Color(0xFF7CB342), Color(0xFFE4F5C0)],
  ];

  Offset _bez(Offset a, Offset c1, Offset c2, Offset b, double t) {
    final mt = 1 - t;
    return a * (mt * mt * mt) +
        c1 * (3 * mt * mt * t) +
        c2 * (3 * mt * t * t) +
        b * (t * t * t);
  }

  void _snake(Canvas canvas, Offset head, Offset tail, double cs, int idx) {
    final pal = _snakePalettes[idx % _snakePalettes.length];
    final d = tail - head;
    final len = d.distance;
    final u = d / len;
    final perp = Offset(-u.dy, u.dx);
    // حجم مختلف لكل وافع + انحناء متبادل يمين/يسار
    final wMax = cs * (0.26 - 0.03 * (idx % 3));
    final side = idx.isEven ? 1.0 : -1.0;
    final k = len * 0.26 * side;
    final c1 = head + d * 0.30 + perp * k;
    final c2 = head + d * 0.72 - perp * k * 0.85;

    // الجسم: مقاطع متتالية تتناقص سماكتها نحو الذيل مع حراشف فاتحة
    const n = 34;
    Offset prev = head;
    for (int i = 1; i <= n; i++) {
      final t = i / n;
      final pt = _bez(head, c1, c2, tail, t);
      final w = wMax * (1.0 - 0.55 * t);
      canvas.drawLine(prev + const Offset(1.5, 2.5), pt + const Offset(1.5, 2.5),
          Paint()
            ..color = Colors.black.withOpacity(0.32)
            ..strokeWidth = w + 2.5
            ..strokeCap = StrokeCap.round);
      canvas.drawLine(prev, pt, Paint()
        ..color = pal[0]
        ..strokeWidth = w + 2.2
        ..strokeCap = StrokeCap.round);
      canvas.drawLine(prev, pt, Paint()
        ..color = pal[1]
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round);
      // لمعة علوية
      canvas.drawLine(prev - Offset(0, w * 0.22), pt - Offset(0, w * 0.22),
          Paint()
            ..color = pal[2].withOpacity(0.55)
            ..strokeWidth = w * 0.18
            ..strokeCap = StrokeCap.round);
      // حرشف فاتح كل بضعة مقاطع
      if (i % 4 == 2) {
        canvas.drawLine(prev, pt, Paint()
          ..color = pal[2].withOpacity(0.85)
          ..strokeWidth = w * 0.5
          ..strokeCap = StrokeCap.round);
      }
      prev = pt;
    }
    // طرف الذيل
    canvas.drawCircle(tail, wMax * 0.16, Paint()..color = pal[1]);

    // الراس: بيضاوية باتجاه الحركة
    final p1 = _bez(head, c1, c2, tail, 0.1);
    final headDir = (p1 - head) / (p1 - head).distance;
    final ang = atan2(headDir.dy, headDir.dx);
    canvas.save();
    canvas.translate(head.dx + 1.5, head.dy + 2.5);
    canvas.rotate(ang);
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(wMax * 0.34, 0),
          width: wMax * 2.5,
          height: wMax * 2.0),
      Paint()..color = Colors.black.withOpacity(0.4),
    );
    canvas.translate(-1.5, -2.5);
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(wMax * 0.34, 0),
          width: wMax * 2.5,
          height: wMax * 2.0),
      Paint()..color = pal[0],
    );
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(wMax * 0.30, -wMax * 0.08),
          width: wMax * 2.1,
          height: wMax * 1.55),
      Paint()..color = pal[1],
    );
    // العيون ببؤب عمودي
    for (final sgn in [-1.0, 1.0]) {
      final ec = Offset(wMax * 0.45, sgn * wMax * 0.40);
      canvas.drawCircle(ec, wMax * 0.22, Paint()..color = Colors.white);
      canvas.drawOval(
        Rect.fromCenter(
            center: ec + Offset(wMax * 0.04, 0),
            width: wMax * 0.13,
            height: wMax * 0.32),
        Paint()..color = const Color(0xFF101418),
      );
    }
    // المنخرين
    for (final sgn in [-1.0, 1.0]) {
      canvas.drawCircle(Offset(wMax * 0.82, sgn * wMax * 0.14), wMax * 0.045,
          Paint()..color = pal[0]);
    }
    // اللسان المشعب
    final tongue = Paint()
      ..color = const Color(0xFFFF3B4E)
      ..strokeWidth = wMax * 0.14
      ..strokeCap = StrokeCap.round;
    final t0 = Offset(wMax * 1.5, 0);
    final t1 = Offset(wMax * 2.05, 0);
    canvas.drawLine(t0, t1, tongue);
    canvas.drawLine(t1, t1 + Offset(wMax * 0.22, -wMax * 0.16), tongue);
    canvas.drawLine(t1, t1 + Offset(wMax * 0.22, wMax * 0.16), tongue);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SnakesBoardPainter old) => false;
}
