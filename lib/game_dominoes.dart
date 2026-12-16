part of 'main.dart';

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

class _DPlaced {
  final int idx;
  final Rect rect;
  final int near, far;
  final Offset dir;
  final bool dbl;
  _DPlaced(this.idx, this.rect, this.near, this.far, this.dir, this.dbl);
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
  int _center = 0; // موقع اول قطعة لُعبت داخل السلسلة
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
    _center = int.tryParse('${d['c']}') ?? ((_chain.length - 1) ~/ 2);
    if (_center < 0 || _center >= _chain.length) _center = 0;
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
        'c': _center,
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
        Sfx.play(_winner == _me
            ? SfxKind.win
            : (_winner == 'draw' ? SfxKind.click : SfxKind.lose));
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
    _sending = true;
    try {
      // الخادم يتحقق من الانتقال كاملًا قبل قبول اللوحة، ويرجع
      // خطأً في جسم الرد عند الرفض (لا استثناء)، فنتحقق منه هنا.
      // بلا رجوع للكتابة المباشرة: عند الرفض نعيد تحميل حالة
      // الخادم بدل إبقاء لوحة محلية غير معتمدة.
      final r = await ApiClient.rpc('iq_domino_push', {
        'p_token': LocalStore.token,
        'p_challenge':
            int.tryParse('${widget.challenge!['id']}') ?? widget.challenge!['id'],
        'p_state': _toMap(),
        'p_turn': _turn,
        'p_winner': _winner,
      });
      if (r is Map && r['error'] != null) {
        throw FormatException('${r['error']}');
      }
    } catch (_) {
      _sending = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر ارسال الحركة، تأكد من الاتصال')),
        );
      }
      try {
        final c = await Challenges.get(widget.challenge!['id']);
        if (c != null && mounted) {
          _over = false;
          _winner = '';
          _apply(c, first: true);
        }
      } catch (_) {}
      return;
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
      _center = 0;
    } else if (side == 'R') {
      final end = _chain.last[1];
      _chain.add(a == end ? [a, b] : [b, a]);
    } else {
      final st = _chain.first[0];
      _chain.insert(0, b == st ? [a, b] : [b, a]);
      _center++;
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
        // بلا رجوع للكتابة المباشرة: الانسحاب عبر الخادم فقط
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
          Text('${widget.oppName} (${_theirs.length})',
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

  static const Color _kEndL = Color(0xFFFFD25A); // الطرف الذهبي (بداية السلسلة)
  static const Color _kEndR = Color(0xFF6EC8FF); // الطرف الازرق (نهاية السلسلة)

  // ---- تخطيط السلسلة (مطابق للعبة الحقيقية في الفيديو) ----
  // اول قطعة لُعبت (_center) تُوضع في وسط الطاولة. تمتد السلسلة منها بذراعين:
  // ذراع نحو الأعلى (القطع التي قبلها) وذراع نحو الأسفل (القطع التي بعدها).
  // كل ذراع يمشي بخط مستقيم حتى يقترب من حافة الطاولة ثم ينعطف 90 درجة،
  // وتتبدل الجهة في كل انعطاف. المزدوجات عرضية دائماً. اذا خرج شيء عن الحافة
  // او تصادم ذراعان نجرّب اتجاه انعطاف آخر (variant) ثم نصغّر القطع.
  List<_DPlaced>? _layoutChain(double s, double w, double h,
      {bool strict = true, int variant = 0}) {
    final n = _chain.length;
    if (n == 0) return [];
    final bounds = Rect.fromLTWH(8, 8, w - 16, h - 16);
    bool fits(Rect r) =>
        !strict ||
        (r.left >= bounds.left - 0.5 &&
            r.top >= bounds.top - 0.5 &&
            r.right <= bounds.right + 0.5 &&
            r.bottom <= bounds.bottom + 0.5);

    Rect rectFor(Offset start, Offset dir, double len, double thick) {
      final ctr = start + dir * (len / 2);
      return dir.dx != 0
          ? Rect.fromCenter(center: ctr, width: len, height: thick)
          : Rect.fromCenter(center: ctr, width: thick, height: len);
    }

    final c = _center.clamp(0, n - 1).toInt();
    final ct = _chain[c];
    final cDbl = ct[0] == ct[1];
    // القطعة الاولى: مزدوجة = افقية (عرضية على الذراعين)، وغير مزدوجة = عمودية
    final cr = Rect.fromCenter(
      center: bounds.center,
      width: cDbl ? s * 2 : s,
      height: cDbl ? s : s * 2,
    );
    if (!fits(cr)) return null;
    final out = <_DPlaced>[_DPlaced(c, cr, ct[0], ct[1], const Offset(0, 1), cDbl)];

    const sideTable = <List<double>>[
      [-1, -1],
      [1, 1],
      [-1, 1],
      [1, -1],
    ];
    final sv = sideTable[variant % 4];

    // step = -1: الذراع العلوي (indices c-1 .. 0)، step = 1: السفلي
    bool arm(int step, double side) {
      var vdir = step.toDouble();
      var hdir = side;
      var d = Offset(0, vdir);
      var p = Offset(cr.center.dx, step < 0 ? cr.top : cr.bottom);
      var last = cr;
      for (var i = c + step; i >= 0 && i < n; i += step) {
        final t = _chain[i];
        final dbl = t[0] == t[1];
        final len = dbl ? s : s * 2;
        final thick = dbl ? s * 2 : s;
        var start = p;
        var r = rectFor(start, d, len, thick);
        if (!fits(r)) {
          final Offset d2;
          if (d.dx == 0) {
            d2 = Offset(hdir, 0);
            hdir = -hdir;
          } else {
            vdir = -vdir;
            d2 = Offset(0, vdir);
          }
          final along = d2.dx != 0 ? last.width : last.height;
          start = last.center + d2 * (along / 2);
          r = rectFor(start, d2, len, thick);
          if (!fits(r)) return false;
          d = d2;
        }
        // الطرف القريب من القطعة السابقة (باتجاه المركز) هو near
        if (step < 0) {
          out.add(_DPlaced(i, r, t[1], t[0], d, dbl));
        } else {
          out.add(_DPlaced(i, r, t[0], t[1], d, dbl));
        }
        p = start + d * len;
        last = r;
      }
      return true;
    }

    if (!arm(-1, sv[0])) return null;
    if (!arm(1, sv[1])) return null;

    if (strict) {
      for (var i = 0; i < out.length; i++) {
        for (var j = i + 1; j < out.length; j++) {
          if (out[i].rect.deflate(1.5).overlaps(out[j].rect.deflate(1.5))) {
            return null;
          }
        }
      }
    }
    return out;
  }

  Widget _placedTile(_DPlaced p, double s) {
    final d = p.dir;
    int a, b;
    bool vert;
    if (p.dbl) {
      a = p.near;
      b = p.far;
      vert = d.dx != 0; // القطعة المزدوجة عمودية على اتجاه السلسلة
    } else if (d.dx > 0) {
      a = p.near; b = p.far; vert = false;
    } else if (d.dx < 0) {
      a = p.far; b = p.near; vert = false;
    } else if (d.dy > 0) {
      a = p.near; b = p.far; vert = true;
    } else {
      a = p.far; b = p.near; vert = true;
    }
    Color? glow;
    if (_chain.length == 1 || p.idx == 0) {
      glow = _kEndL;
    } else if (p.idx == _chain.length - 1) {
      glow = _kEndR;
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        boxShadow: glow == null
            ? null
            : [BoxShadow(color: glow.withOpacity(0.9), blurRadius: 12)],
      ),
      child: DominoTileW(a, b, s: s, vertical: vert),
    );
  }

  Widget _pile() => GestureDetector(
        onTap: _drawTap,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: 46,
            height: 60,
            child: Stack(children: [
              for (var k = 2; k >= 0; k--)
                Positioned(
                  left: k * 3.0,
                  top: k * 3.0,
                  child: Opacity(
                    opacity: _yard.isEmpty ? 0.25 : 1,
                    child: Container(
                      width: 36,
                      height: 50,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE9DDBB),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFF8A7440)),
                        boxShadow: const [
                          BoxShadow(color: Colors.black45, blurRadius: 4)
                        ],
                      ),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 4),
          Text('${_yard.length}',
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 15)),
          const Text('السحب',
              style: TextStyle(color: Colors.white60, fontSize: 11)),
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
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: LayoutBuilder(builder: (ctx, c) {
            const pileW = 66.0;
            final w = c.maxWidth - pileW;
            final h = c.maxHeight;
            var s = 10.0;
            List<_DPlaced>? placed;
            for (var cand = 30.0; cand >= 10 && placed == null; cand -= 2) {
              for (var v = 0; v < 4; v++) {
                final r = _layoutChain(cand, w, h, variant: v);
                if (r != null) {
                  s = cand;
                  placed = r;
                  break;
                }
              }
            }
            placed ??= _layoutChain(10, w, h, strict: false) ?? [];
            return Stack(children: [
              if (_chain.isEmpty)
                Positioned(
                  left: 0,
                  top: 0,
                  width: w,
                  height: h,
                  child: const Center(
                    child: Text('ابدأ بأي قطعة',
                        style: TextStyle(color: Colors.white60, fontSize: 18)),
                  ),
                ),
              for (final p in placed)
                Positioned.fromRect(rect: p.rect, child: _placedTile(p, s)),
              Positioned(
                right: 4,
                top: 0,
                bottom: 0,
                width: pileW - 8,
                child: Center(child: _pile()),
              ),
            ]);
          }),
        ),
      );

  Widget _endChip(String label, int v, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: c.withOpacity(0.16),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: c, width: 1.4),
        ),
        child: Text('$label: $v',
            style: TextStyle(color: c, fontWeight: FontWeight.bold, fontSize: 14)),
      );

  Widget _endsBar() => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _endChip('الطرف الذهبي', _chain.first[0], _kEndL),
          const SizedBox(width: 10),
          _endChip('الطرف الأزرق', _chain.last[1], _kEndR),
        ]),
      );

  Widget _hand() => SizedBox(
        height: 122,
        child: LayoutBuilder(
          builder: (ctx, c) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: c.maxWidth - 28),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _mine.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: _handTile(i),
                    ),
                ],
              ),
            ),
          ),
        ),
      );

  Widget _handTile(int i) {
    final t = _mine[i];
    final ok = _myTurn && _fits(t);
    final sel = i == _sel;
    return GestureDetector(
      onTap: () => _tapTile(i),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: EdgeInsets.only(top: sel ? 0 : 14, bottom: sel ? 14 : 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          boxShadow:
              ok ? [BoxShadow(color: kGold.withOpacity(0.9), blurRadius: 16)] : null,
        ),
        child: Opacity(
          opacity: _myTurn && !ok ? 0.45 : 1,
          child: DominoTileW(t[0], t[1], s: 46, vertical: true),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showSides = _sel >= 0 && _myTurn;
    return PopScope(
      canPop: _over || !_online,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: GameScaffold(
        actions: const [SfxToggle()],
        title: _online ? 'دومينو ضد ${widget.oppName}' : 'الدومينو',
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
            if (_chain.isNotEmpty) _endsBar(),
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
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  goldButton('الطرف الذهبي (${_chain.first[0]})', () => _chooseSide('L'),
                      icon: Icons.touch_app),
                  const SizedBox(width: 10),
                  goldButton('الطرف الأزرق (${_chain.last[1]})', () => _chooseSide('R'),
                      icon: Icons.touch_app),
                ]),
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
