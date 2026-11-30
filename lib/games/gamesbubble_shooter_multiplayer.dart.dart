import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import '../mam.dart';
import 'multiplayer_game_screen.dart';

class BubbleShooterMultiplayer extends MultiplayerGameScreen {
  const BubbleShooterMultiplayer({
    super.key,
    required super.challengeId,
    required super.isChallenger,
    required super.opponentNumber,
    required super.opponentName,
    super.opponentPhoto,
  });

  @override
  State<BubbleShooterMultiplayer> createState() =>
      _BubbleShooterMultiplayerState();
}

class _BubbleShooterMultiplayerState
    extends MultiplayerGameScreenState<BubbleShooterMultiplayer> {
  final List<Color> _palette = const [
    Colors.redAccent,
    Colors.blueAccent,
    Colors.greenAccent,
    Colors.amber,
    Colors.purpleAccent,
  ];
  late List<Color> _bubbles;
  int _myScore = 0;
  int _oppScore = 0;
  int _timeLeft = 30;
  Timer? _timer;
  bool _finishedLocal = false;
  String _winner = '';

  @override
  void initState() {
    super.initState();
    _bubbles = List.generate(
      16,
      (_) => _palette[Random().nextInt(_palette.length)],
    );
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_timeLeft > 0 && _winner.isEmpty) {
        setState(() => _timeLeft--);
      } else if (!_finishedLocal) {
        t.cancel();
        _finishRound();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  void onChallengeUpdated(Map<String, dynamic> data) {
    final raw = data['game_data'];
    final gd = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    final sc = gd['scores'] is Map
        ? Map<String, dynamic>.from(gd['scores'])
        : <String, dynamic>{};

    setState(() {
      _oppScore = (sc[widget.opponentNumber] as num?)?.toInt() ?? _oppScore;
      _winner = (data['winner_number'] ?? '').toString();
    });
  }

  void _popBubble(int index) {
    if (_timeLeft <= 0 || _finishedLocal || _winner.isNotEmpty) return;
    setState(() {
      _myScore += 10;
      _bubbles[index] = _palette[Random().nextInt(_palette.length)];
    });
  }

  Future<void> _finishRound() async {
    _finishedLocal = true;
    final latest = await ApiClient.getChallenge(widget.challengeId);
    final raw = latest?['game_data'];
    final gd = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    final sc = gd['scores'] is Map
        ? Map<String, dynamic>.from(gd['scores'])
        : <String, dynamic>{};

    sc[LocalStore.personalNumber] = _myScore;
    gd['scores'] = sc;

    if (sc.containsKey(widget.opponentNumber)) {
      final opp = (sc[widget.opponentNumber] as num).toInt();
      final win = _myScore > opp
          ? LocalStore.personalNumber
          : (opp > _myScore ? widget.opponentNumber : 'draw');
      await ApiClient.finishChallenge(
        challengeId: widget.challengeId,
        winnerNumber: win,
        finalGameData: gd,
      );
    } else {
      await sendMove(
        {'score': _myScore},
        gd,
        widget.opponentNumber,
      );
    }
  }

  @override
  Widget buildGameContent(
    BuildContext context,
    Map<String, dynamic> challenge,
  ) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: kNight,
        appBar: iqAppBar(
          title: Text('قاذفة الفقاعات ($_timeLeft ث)'),
        ),
        body: Stack(
          children: [
            const GeoPattern(color: Color(0x14F3D98B)),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Text(
                    'نقاطك: $_myScore   |   نقاط ${widget.opponentName}: $_oppScore',
                    style: const TextStyle(
                      color: kGoldLight,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Expanded(
                    child: GridView.builder(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                      ),
                      itemCount: _bubbles.length,
                      itemBuilder: (_, i) => PressScale(
                        onTap: () => _popBubble(i),
                        child: Container(
                          decoration: BoxDecoration(
                            color: _bubbles[i],
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                            boxShadow: [
                              BoxShadow(
                                color: _bubbles[i].withOpacity(0.5),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_finishedLocal && _winner.isEmpty)
              Container(
                color: Colors.black87,
                child: const Center(
                  child: Text(
                    'انتهى وقتك! بانتظار إنهاء صديقك...',
                    style: TextStyle(
                      color: kGold,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            if (_winner.isNotEmpty)
              Container(
                color: Colors.black87,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _winner == 'draw'
                            ? 'تعادل!'
                            : (_winner == LocalStore.personalNumber
                                ? 'مبروك الفوز!'
                                : 'فاز ${widget.opponentName}!'),
                        style: const TextStyle(
                          color: kGold,
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('العودة للقائمة'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}