part of 'main.dart';

// ---------------------- البطاقات المتشابهة (الذاكرة) ----------------------
const List<String> _kMemEmojis = [
  '🐪', '🌴', '☕', '🍉', '🕌', '⚽', '🎲', '🌙', '⭐', '🍯',
  '🐎', '🦅', '🎻', '🍇', '🌶️', '🏺', '🚤', '🎯', '🍋', '🔔',
];

class MemoryScreen extends StatefulWidget {
  const MemoryScreen({super.key});
  @override
  State<MemoryScreen> createState() => _MemoryScreenState();
}

class _MemoryScreenState extends State<MemoryScreen> {
  // مستوى: عدد الازواج والاعمدة
  static const _levels = [
    {'name': 'سهل', 'pairs': 6, 'cols': 3},
    {'name': 'وسط', 'pairs': 8, 'cols': 4},
    {'name': 'صعب', 'pairs': 10, 'cols': 4},
  ];
  int _lv = 1;
  List<String> _cards = [];
  List<bool> _up = [];
  List<bool> _done = [];
  int _first = -1;
  bool _lock = false;
  int _moves = 0;
  int _secs = 0;
  int _best = 0;
  bool _won = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _newGame();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadBest() async {
    final b = await GameStore.getInt('mem_best_$_lv');
    if (mounted) setState(() => _best = b);
  }

  void _newGame() {
    _timer?.cancel();
    final pairs = _levels[_lv]['pairs'] as int;
    final pool = List<String>.from(_kMemEmojis)..shuffle(_mpRng);
    final c = [...pool.take(pairs), ...pool.take(pairs)]..shuffle(_mpRng);
    setState(() {
      _cards = c;
      _up = List.filled(c.length, false);
      _done = List.filled(c.length, false);
      _first = -1;
      _lock = false;
      _moves = 0;
      _secs = 0;
      _won = false;
    });
    _loadBest();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && !_won) setState(() => _secs++);
    });
  }

  Future<void> _tap(int i) async {
    if (_lock || _up[i] || _done[i] || _won) return;
    Sfx.play(SfxKind.flip);
    setState(() => _up[i] = true);
    if (_first < 0) {
      _first = i;
      return;
    }
    final a = _first;
    _first = -1;
    _moves++;
    if (_cards[a] == _cards[i]) {
      _lock = true;
      await Future.delayed(const Duration(milliseconds: 350));
      if (!mounted) return;
      Sfx.play(SfxKind.good);
      setState(() {
        _done[a] = true;
        _done[i] = true;
        _lock = false;
      });
      if (_done.every((e) => e)) _finish();
    } else {
      _lock = true;
      await Future.delayed(const Duration(milliseconds: 800));
      if (!mounted) return;
      Sfx.play(SfxKind.bad);
      setState(() {
        _up[a] = false;
        _up[i] = false;
        _lock = false;
      });
    }
  }

  Future<void> _finish() async {
    _timer?.cancel();
    Sfx.play(SfxKind.win);
    // النقاط: كلما قلت الحركات والوقت ارتفعت
    final pairs = _levels[_lv]['pairs'] as int;
    final score = max(10, pairs * 100 - _moves * 8 - _secs * 2);
    if (score > _best) {
      await GameStore.setInt('mem_best_$_lv', score);
      _best = score;
    }
    if (mounted) setState(() => _won = true);
  }

  Widget _card(int i) {
    final show = _up[i] || _done[i];
    return GestureDetector(
      onTap: () => _tap(i),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: show ? 1 : 0),
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeInOut,
        builder: (_, t, __) {
          final angle = t * pi;
          final front = t > 0.5;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateY(angle),
            child: front
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(pi),
                    child: _face(i),
                  )
                : _back(),
          );
        },
      ),
    );
  }

  Widget _back() => Container(
        decoration: BoxDecoration(
          gradient: kHeaderGradient,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: kGoldLight, width: 1.6),
          boxShadow: const [
            BoxShadow(color: Colors.black38, blurRadius: 8, offset: Offset(0, 4))
          ],
        ),
        child: const Center(
          child: Text('؟',
              style: TextStyle(
                  color: kGoldLight, fontSize: 30, fontWeight: FontWeight.bold)),
        ),
      );

  Widget _face(int i) => Container(
        decoration: BoxDecoration(
          gradient: _done[i]
              ? const LinearGradient(
                  colors: [Color(0xFFD7FFF5), Color(0xFF7AE8CF)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight)
              : const LinearGradient(
                  colors: [Colors.white, Color(0xFFFFF1C9)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: _done[i] ? kTurquoise : kGold, width: 2),
          boxShadow: [
            BoxShadow(
                color: (_done[i] ? kTurquoise : kGold).withOpacity(0.5),
                blurRadius: 10,
                offset: const Offset(0, 4))
          ],
        ),
        child: Center(
          child: FittedBox(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Text(_cards[i], style: const TextStyle(fontSize: 40)),
            ),
          ),
        ),
      );

  Widget _chip(String t, String v) => Expanded(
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
    final cols = _levels[_lv]['cols'] as int;
    return GameScaffold(
      actions: const [SfxToggle()],
      title: 'البطاقات المتشابهة',
      child: Stack(children: [
        Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: Row(children: [
              for (var i = 0; i < _levels.length; i++) ...[
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      Sfx.play(SfxKind.click);
                      _lv = i;
                      _newGame();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        gradient: i == _lv ? kGoldGradient : null,
                        color: i == _lv ? null : Colors.white10,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Center(
                        child: Text('${_levels[i]['name']}',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: i == _lv ? kNight : Colors.white70)),
                      ),
                    ),
                  ),
                ),
                if (i < _levels.length - 1) const SizedBox(width: 8),
              ]
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(children: [
              _chip('الحركات', '$_moves'),
              const SizedBox(width: 8),
              _chip('الوقت', '${_secs ~/ 60}:${(_secs % 60).toString().padLeft(2, '0')}'),
              const SizedBox(width: 8),
              _chip('الافضل', _best == 0 ? '-' : '$_best'),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: LayoutBuilder(builder: (ctx, c) {
                // نحسب نسبة البطاقة من المساحة المتاحة حتى لا تتقطع في المستوى الصعب
                final rows = (_cards.length / cols).ceil();
                final cw = (c.maxWidth - 10 * (cols - 1)) / cols;
                final ch = (c.maxHeight - 10 * (rows - 1)) / rows;
                final ratio = (cw / ch).clamp(0.5, 1.2).toDouble();
                return GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _cards.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: ratio,
                  ),
                  itemBuilder: (_, i) => _card(i),
                );
              }),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: goldButton('لعبة جديدة', _newGame, icon: Icons.refresh),
          ),
        ]),
        if (_won) ...[
          const Positioned.fill(child: IgnorePointer(child: ConfettiBurst())),
          Center(
            child: GlassCard(
              padding: const EdgeInsets.all(22),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                glowCircle('🏆', size: 90),
                const SizedBox(height: 8),
                const Text('احسنت! 🎉',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold)),
                Text('$_moves حركة في $_secs ثانية',
                    style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 12),
                goldButton('العب مرة ثانية', _newGame, icon: Icons.replay),
              ]),
            ),
          ),
        ],
      ]),
    );
  }
}
