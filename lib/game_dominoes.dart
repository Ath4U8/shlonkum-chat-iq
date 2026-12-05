part of 'iq_NEW_secure.dart';

// ---------------------- الدومينو ----------------------
// وضعان في شاشة واحدة: ضد الجوال (challenge == null) او ضد صديق اونلاين.
// حالة اللعبة تُحفظ في game_data: chain, hands, yard, passes

List<List<int>> _dTiles(dynamic v) => (v is List ? v : [])
    .map<List<int>>((e) => (e as List).map<int>((x) => int.parse('$x')).toList())
    .toList();

int _dPips(List<List<int>> h) => h.fold(0, (s, t) => s + t[0] + t[1]);

class DominoLogic {
  // توزيع 7 قطع لكل لاعب والباقي سحب
  static Map<String, dynamic> deal(String a, String b) {
    final all = <List<int>>[];
    for (var i = 0; i <= 6; i++) {
      for (var j = i; j <= 6; j++) {
        all.add([i, j]);
      }
    }
    all.shuffle(_mpRng);
    return {
      'chain': <List<int>>[],
      'hands': {
        a: all.sublist(0, 7),
        b: all.sublist(7, 14),
      },
      'yard': all.sublist(14),
      'passes': 0,
    };
  }
}

class _DominoPainter extends CustomPainter {
  final int a, b;
  final bool vertical;
  _DominoPainter(this.a, this.b, this.vertical);

  static const _pos = <int, List<Offset>>{
    0: [],
    1: [Offset(.5, .5)],
    2: [Offset(.28, .28), Offset(.72, .72)],
    3: [Offset(.28, .28), Offset(.5, .5), Offset(.72, .72)],
    4: [Offset(.28, .28), Offset(.72, .28), Offset(.28, .72), Offset(.72, .72)],
    5: [
      Offset(.28, .28), Offset(.72, .28), Offset(.5, .5),
      Offset(.28, .72), Offset(.72, .72)
    ],
    6: [
      Offset(.28, .24), Offset(.72, .24), Offset(.28, .5),
      Offset(.72, .5), Offset(.28, .76), Offset(.72, .76)
    ],
  };

  void _half(Canvas c, Rect r, int v) {
    final rad = r.shortestSide * 0.085;
    for (final p in _pos[v]!) {
      final o = Offset(r.left + p.dx * r.width, r.top + p.dy * r.height);
      c.drawCircle(o + Offset(0, rad * 0.35), rad, Paint()..color = Colors.black26);
      c.drawCircle(
        o,
        rad,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.4, -0.4),
            colors: const [Color(0xFF3A3A44), Color(0xFF0B0B10)],
          ).createShader(Rect.fromCircle(center: o, radius: rad)),
      );
    }
  }

  @override
  void paint(Canvas canvas, Size s) {
    final rr = RRect.fromRectAndRadius(
        Offset.zero & s, Radius.circular(s.shortestSide * 0.16));
    canvas.drawShadow(Path()..addRRect(rr), Colors.black, 5, true);
    canvas.drawRRect(
      rr,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFFFF), Color(0xFFF3E8CC), Color(0xFFD9C79A)],
        ).createShader(Offset.zero & s),
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFF8A7440),
    );
    final Rect r1, r2;
    if (vertical) {
      r1 = Rect.fromLTWH(0, 0, s.width, s.height / 2);
      r2 = Rect.fromLTWH(0, s.height / 2, s.width, s.height / 2);
      canvas.drawLine(Offset(s.width * .12, s.height / 2),
          Offset(s.width * .88, s.height / 2),
          Paint()..color = const Color(0xFF8A7440)..strokeWidth = 1.6);
    } else {
      r1 = Rect.fromLTWH(0, 0, s.width / 2, s.height);
      r2 = Rect.fromLTWH(s.width / 2, 0, s.width / 2, s.height);
      canvas.drawLine(Offset(s.width / 2, s.height * .12),
          Offset(s.width / 2, s.height * .88),
          Paint()..color = const Color(0xFF8A7440)..strokeWidth = 1.6);
    }
    _half(canvas, r1, a);
    _half(canvas, r2, b);
  }

  @override
  bool shouldRepaint(covariant _DominoPainter o) =>
      o.a != a || o.b != b || o.vertical != vertical;
}

class DominoTileW extends StatelessWidget {
  final int a, b;
  final double s;
  final bool vertical;
  const DominoTileW(this.a, this.b,
      {super.key, this.s = 40, this.vertical = false});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: vertical ? s : s * 2,
        height: vertical ? s * 2 : s,
        child: CustomPaint(painter: _DominoPainter(a, b, vertical)),
      );
}

class DominoScreen extends StatefulWidget {
  final Map? challenge;
  final bool iAmChallenger;
  final String oppNumber;
  final String oppName;
  const DominoScreen({
    super.key,
    this.challenge,
    this.iAmChallenger = true,
    this.oppNumber = '',
    this.oppName = 'الجوال',
  });
  @override
  State<DominoScreen> createState() => _DominoScreenState();
}

class _DominoScreenState extends State<DominoScreen> {
  List<List<int>> _chain = [];
  List<List<int>> _yard = [];
  Map<String, List<List<int>>> _hands = {};
  int _passes = 0;
  String _turn = '';
  String _winner = '';
  bool _over = false;
  int _sel = -1;
  bool _sending = false;
  bool _busy = false;
  Timer? _poll;

  bool get _online => widget.challenge != null;
  String get _me => _online ? LocalStore.personalNumber : 'me';
  String get _opp => _online ? widget.oppNumber : 'cpu';
  List<List<int>> get _mine => _hands[_me] ?? [];
  List<List<int>> get _theirs => _hands[_opp] ?? [];

  @override
  void initState() {
    super.initState();
    if (_online) {
      _apply(widget.challenge!, first: true);
      _poll = Timer.periodic(
          const Duration(milliseconds: 1500), (_) => _pollRemote());
    } else {
      final d = DominoLogic.deal('me', 'cpu');
      _load(d);
      _turn = 'me';
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  void _load(Map d) {
    _chain = _dTiles(d['chain']);
    _yard = _dTiles(d['yard']);
    _passes = int.tryParse('${d['passes']}') ?? 0;
    final h = d['hands'];
    _hands = {};
    if (h is Map) {
      h.forEach((k, v) => _hands['$k'] = _dTiles(v));
    }
  }

  Map<String, dynamic> _toMap() => {
        'chain': _chain,
        'hands': _hands,
        'yard': _yard,
        'passes': _passes,
      };

  // ---- اونلاين ----
  void _apply(Map c, {bool first = false}) {
    if (_sending) return;
    final gdRaw = c['game_data'];
    final gd = gdRaw is Map ? Map<String, dynamic>.from(gdRaw) : <String, dynamic>{};
    final oldLen = _chain.length;
    setState(() {
      _load(gd);
      _turn = '${c['current_turn'] ?? ''}';
      final fin = '${c['status']}' == 'finished';
      if (fin && !_over) {
        _over = true;
        _winner = '${c['winner_number'] ?? ''}';
        Sfx.play(_winner == _me ? SfxKind.win : SfxKind.lose);
      }
    });
    if (!first && _chain.length > oldLen) Sfx.play(SfxKind.tile);
    if (_over) _poll?.cancel();
  }

  Future<void> _pollRemote() async {
    if (_busy || _sending || _over) return;
    _busy = true;
    try {
      final c = await Challenges.get(widget.challenge!['id']);
      if (c != null && mounted) _apply(c);
    } catch (_) {}
    _busy = false;
  }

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
    _sending = true;
    try {
      await Challenges.patch(widget.challenge!['id'], body);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر ارسال الحركة، تأكد من الاتصال')),
        );
      }
    }
    _sending = false;
    if (_over) _poll?.cancel();
  }

  // ---- منطق اللعب ----
  bool _fits(List<int> t) =>
      _chain.isEmpty ||
      t.contains(_chain.first[0]) ||
      t.contains(_chain.last[1]);

  List<String> _sides(List<int> t) {
    if (_chain.isEmpty) return ['R'];
    final r = <String>[];
    if (t.contains(_chain.first[0])) r.add('L');
    if (t.contains(_chain.last[1])) r.add('R');
    return r;
  }

  String _endCheck() {
    for (final e in _hands.entries) {
      if (e.value.isEmpty) return e.key;
    }
    if (_passes >= 2) {
      final m = _dPips(_mine), o = _dPips(_theirs);
      if (m == o) return 'draw';
      return m < o ? _me : _opp;
    }
    return '';
  }

  void _finish(String w) {
    _over = true;
    _winner = w;
    _poll?.cancel();
    Sfx.play(w == _me ? SfxKind.win : (w == 'draw' ? SfxKind.click : SfxKind.lose));
  }

  void _doPlay(String who, int idx, String side) {
    final hand = _hands[who]!;
    final t = hand.removeAt(idx);
    final a = t[0], b = t[1];
    if (_chain.isEmpty) {
      _chain.add([a, b]);
    } else if (side == 'R') {
      final end = _chain.last[1];
      _chain.add(a == end ? [a, b] : [b, a]);
    } else {
      final st = _chain.first[0];
      _chain.insert(0, b == st ? [a, b] : [b, a]);
    }
    _passes = 0;
    _sel = -1;
    Sfx.play(SfxKind.tile);
    final w = _endCheck();
    if (w.isNotEmpty) {
      _finish(w);
    } else {
      _turn = who == _me ? _opp : _me;
    }
  }

  void _doDraw(String who) {
    if (_yard.isEmpty) return;
    _hands[who]!.add(_yard.removeLast());
    Sfx.play(SfxKind.flip);
  }

  void _doPass(String who) {
    _passes++;
    final w = _endCheck();
    if (w.isNotEmpty) {
      _finish(w);
    } else {
      _turn = who == _me ? _opp : _me;
    }
  }

  bool get _myTurn => !_over && _turn == _me;
  bool get _hasMove => _mine.any(_fits);

  Future<void> _after() async {
    if (_online) {
      await _push();
    } else if (!_over && _turn == 'cpu') {
      _cpu();
    }
  }

  void _tapTile(int i) {
    if (!_myTurn) return;
    final t = _mine[i];
    final sides = _sides(t);
    if (sides.isEmpty) {
      Sfx.play(SfxKind.bad);
      HapticFeedback.lightImpact();
      return;
    }
    if (sides.length == 1) {
      setState(() => _doPlay(_me, i, sides.first));
      _after();
    } else {
      Sfx.play(SfxKind.click);
      setState(() => _sel = i);
    }
  }

  void _chooseSide(String s) {
    if (_sel < 0) return;
    final i = _sel;
    setState(() => _doPlay(_me, i, s));
    _after();
  }

  void _drawTap() {
    if (!_myTurn || _hasMove || _yard.isEmpty) return;
    setState(() => _doDraw(_me));
    if (_online) _push();
  }

  void _passTap() {
    if (!_myTurn || _hasMove || _yard.isNotEmpty) return;
    setState(() => _doPass(_me));
    _after();
  }

  Future<void> _cpu() async {
    await Future.delayed(const Duration(milliseconds: 900));
    while (mounted && !_over && _turn == 'cpu') {
      final hand = _hands['cpu']!;
      var best = -1;
      var bestVal = -1;
      for (var i = 0; i < hand.length; i++) {
        if (_fits(hand[i])) {
          final v = hand[i][0] + hand[i][1] + (hand[i][0] == hand[i][1] ? 3 : 0);
          if (v > bestVal) {
            bestVal = v;
            best = i;
          }
        }
      }
      if (best >= 0) {
        setState(() => _doPlay('cpu', best, _sides(hand[best]).first));
        return;
      }
      if (_yard.isNotEmpty) {
        setState(() => _doDraw('cpu'));
        await Future.delayed(const Duration(milliseconds: 500));
        continue;
      }
      setState(() => _doPass('cpu'));
      return;
    }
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
        await Challenges.patch(widget.challenge!['id'], {
          'status': 'finished',
          'winner_number': widget.oppNumber,
          'finished_at': DateTime.now().toUtc().toIso8601String(),
        });
      } catch (_) {}
      if (mounted) Navigator.pop(context);
    }
  }

  void _restart() {
    setState(() {
      _load(DominoLogic.deal('me', 'cpu'));
      _turn = 'me';
      _over = false;
      _winner = '';
      _sel = -1;
    });
  }

  // ---- واجهة ----
  String get _status {
    if (_over) {
      if (_winner == _me) return 'فزت! 🎉';
      if (_winner == 'draw') return 'تعادل 🤝';
      return '${widget.oppName} فاز';
    }
    if (!_myTurn) return 'دور ${widget.oppName}...';
    if (_hasMove) return 'دورك: اختر قطعة';
    if (_yard.isNotEmpty) return 'لا توجد قطعة مناسبة، اسحب';
    return 'لا توجد حركة، مرّر الدور';
  }

  Widget _oppBar() => GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        radius: 16,
        child: Row(children: [
          Text(widget.oppName,
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold)),
          const SizedBox(width: 10),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (var i = 0; i < _theirs.length; i++)
                  Container(
                    width: 14,
                    height: 26,
                    margin: const EdgeInsets.only(left: 3),
                    decoration: BoxDecoration(
                      gradient: kGoldGradient,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ]),
            ),
          ),
          Text('سحب: ${_yard.length}',
              style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ]),
      );

  Widget _board() => Container(
        decoration: BoxDecoration(
          gradient: const RadialGradient(
            colors: [Color(0xFF1C7A55), Color(0xFF0B4A33)],
            radius: 0.9,
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: kGoldLight.withOpacity(0.8), width: 2),
          boxShadow: const [
            BoxShadow(color: Colors.black45, blurRadius: 16, offset: Offset(0, 8))
          ],
        ),
        child: _chain.isEmpty
            ? const Center(
                child: Text('ابدأ بأي قطعة',
                    style: TextStyle(color: Colors.white60, fontSize: 16)))
            : SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: Center(
                  // اتجاه ثابت من اليسار لليمين، والسلسلة تلتف كالثعبان
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: LayoutBuilder(
                      builder: (c, cons) => _snake(cons.maxWidth),
                    ),
                  ),
                ),
              ),
      );

  // مسار متصل كالثعبان: كل قطعة تلتصق مباشرة بنهاية القطعة قبلها، وحين
  // تصل للحافة يلتف الصف للاسفل ويكمل من نفس نقطة الالتفاف بلا فجوة،
  // فلا يظهر كسطرين منفصلين بل كخط واحد متواصل.
  // سلسلة واحدة متصلة بلا أي فجوة: الصفوف ملتصقة ببعضها تماماً (بلا مسافة
  // رأسية)، وقطعة الالتفاف نفسها تُرسم عمودية بطول صفين، فتلامس القطعة
  // التي فوقها والقطعة التي تحتها معاً، فتصير جسراً حقيقياً لا فراغاً.
  Widget _snake(double maxW) {
    const s = 30.0;
    const flatW = s * 2;
    const gap = 2.0;
    const rowH = s * 2;

    double x = 0;
    int row = 0;
    int dir = 1; // 1 = يمين، -1 = يسار
    double maxX = 0;
    int maxRow = 0;
    final widgets = <Widget>[];

    for (var ci = 0; ci < _chain.length; ci++) {
      final t = _chain[ci];
      final isDouble = t[0] == t[1];
      final top = row * rowH;

      final needTurn = !isDouble &&
          ((dir == 1 && x > 0 && x + flatW > maxW) ||
              (dir == -1 && x < maxW && x - flatW < 0));

      if (needTurn) {
        // قطعة الالتفاف: CustomPaint مباشرة بارتفاع 3s
        // حتى لا تتقلص لـ 2s مثل DominoTileW
        // تبدي من top + s/2، وخط الفصل مالها على حدود الصف
        final left = dir == 1 ? x : x - s;

        widgets.add(Positioned(
          left: left,
          top: top + s / 2,
          width: s,
          height: s * 3,
          child: CustomPaint(
            painter: _DominoPainter(t[0], t[1], true),
          ),
        ));

        maxX = max(maxX, left + s);
        row += 1;
        maxRow = max(maxRow, row);
        dir = -dir;

        x = dir == -1 ? left : left + s;
        continue;
      }

      if (isDouble) {
        // الدوبل: عمودي بنص السطر
        // أبعاد Positioned مطابقة تماماً لـ DominoTileW
        // width = s ، height = 2s
        final w = s;
        final left = dir == 1 ? x : x - w;
        widgets.add(Positioned(
          left: left,
          top: top,
          width: w,
          height: rowH,
          child: DominoTileW(t[0], t[1], s: s, vertical: true),
        ));
        x = dir == 1 ? left + w + gap : left - gap;
        maxX = max(maxX, left + w);
        maxRow = max(maxRow, row);
        continue;
      }

      // قطعة عادية أفقية، منتصفة بنص الصف
      // قلب a و b من نمشي يسار
      final left = dir == 1 ? x : x - flatW;
      final a = dir == 1 ? t[0] : t[1];
      final b = dir == 1 ? t[1] : t[0];

      widgets.add(Positioned(
        left: left,
        top: top + s / 2,
        width: flatW - gap,
        height: s,
        child: DominoTileW(a, b, s: s, vertical: false),
      ));

      x = dir == 1 ? left + flatW + gap : left - gap;
      maxX = max(maxX, left + flatW);
      maxRow = max(maxRow, row);
    }

    // ارتفاع الحاوية يكفي دائماً:
    // أسفل آخر التفاف = (row * 2 + 3.5) * s
    // ارتفاع الحاوية = (row * 2 + 4) * s
    // يعني يبقى 0.5s فراغ، ما يصير قص
    return SizedBox(
      width: maxW,
      height: (maxRow + 1) * rowH,
      child: Stack(children: widgets),
    );
  }


  Widget _hand() => SizedBox(
        height: 104,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          itemCount: _mine.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final t = _mine[i];
            final ok = _myTurn && _fits(t);
            final sel = i == _sel;
            return GestureDetector(
              onTap: () => _tapTile(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                margin: EdgeInsets.only(top: sel ? 0 : 10, bottom: sel ? 10 : 0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: ok
                      ? [BoxShadow(color: kGold.withOpacity(0.8), blurRadius: 14)]
                      : null,
                ),
                child: Opacity(
                  opacity: _myTurn && !ok ? 0.5 : 1,
                  child: DominoTileW(t[0], t[1], s: 40, vertical: true),
                ),
              ),
            );
          },
        ),
      );

  @override
  Widget build(BuildContext context) {
    final showSides = _sel >= 0 && _myTurn;
    return PopScope(
      canPop: _over || !_online,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: GameScaffold(
        title: _online ? 'دومينو ضد ${widget.oppName}' : 'الدومينو',
        actions: const [SfxToggle()],
        child: Stack(children: [
          Column(children: [
            Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                child: _oppBar()),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: _board(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_status,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold)),
            ),
            if (showSides)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        goldButton('من اليسار', () => _chooseSide('L'),
                            icon: Icons.arrow_back),
                        const SizedBox(width: 10),
                        goldButton('من اليمين', () => _chooseSide('R'),
                            icon: Icons.arrow_forward),
                      ]),
                ),
              ),
            if (_myTurn && !_hasMove && !_over)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: _yard.isNotEmpty
                    ? goldButton('اسحب قطعة', _drawTap, icon: Icons.download)
                    : goldButton('مرّر الدور', _passTap, icon: Icons.skip_next),
              ),
            if (!_over) _hand(),
            if (_over)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (!_online) ...[
                    goldButton('العب مرة ثانية', _restart, icon: Icons.replay),
                    const SizedBox(width: 10),
                  ],
                  goldButton('رجوع', () => Navigator.pop(context),
                      icon: Icons.arrow_back),
                ]),
              ),
            const SizedBox(height: 8),
          ]),
          if (_over && _winner == _me)
            const Positioned.fill(child: IgnorePointer(child: ConfettiBurst())),
        ]),
      ),
    );
  }
}
