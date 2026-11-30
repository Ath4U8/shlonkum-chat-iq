import 'dart:math';
import 'package:flutter/material.dart';
import '../mam.dart';
import 'multiplayer_game_screen.dart';

class LetterSortMultiplayer extends MultiplayerGameScreen {
  const LetterSortMultiplayer({
    super.key,
    required super.challengeId,
    required super.isChallenger,
    required super.opponentNumber,
    required super.opponentName,
    super.opponentPhoto,
  });

  @override
  State<LetterSortMultiplayer> createState() => _LetterSortMultiplayerState();
}

class _LetterSortMultiplayerState
    extends MultiplayerGameScreenState<LetterSortMultiplayer> {
  static const List<String> _bank = [
    'بغداد',
    'البصرة',
    'الموصل',
    'دجلة',
    'الفرات',
    'النخيل',
    'العراق',
    'سامراء',
    'كربلاء',
    'أربيل',
  ];

  final _ctrl = TextEditingController();
  String _targetWord = '';
  String _scrambled = '';
  String _winner = '';
  bool _initialized = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  String _scramble(String w) {
    final chars = w.split('')..shuffle(Random());
    return chars.join(' - ');
  }

  @override
  void onChallengeUpdated(Map<String, dynamic> data) {
    final raw = data['game_data'];
    final gd = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};

    if ((gd['word'] ?? '').toString().isEmpty &&
        widget.isChallenger &&
        !_initialized) {
      _initialized = true;
      final chosen = _bank[Random().nextInt(_bank.length)];
      final scr = _scramble(chosen);
      ApiClient.updateRows(
        'game_challenges',
        {'id': 'eq.${widget.challengeId}'},
        {
          'game_data': {'word': chosen, 'scrambled': scr},
        },
      );
      return;
    }

    setState(() {
      _targetWord = (gd['word'] ?? '').toString();
      _scrambled = (gd['scrambled'] ?? '').toString();
      _winner = (data['winner_number'] ?? '').toString();
    });
  }

  Future<void> _checkGuess() async {
    if (_winner.isNotEmpty || _targetWord.isEmpty) return;
    final guess = _ctrl.text.trim();
    if (guess == _targetWord) {
      await ApiClient.finishChallenge(
        challengeId: widget.challengeId,
        winnerNumber: LocalStore.personalNumber,
        finalGameData: {
          'word': _targetWord,
          'scrambled': _scrambled,
        },
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('إجابة غير صحيحة، حاول مرة أخرى!')),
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
        appBar: iqAppBar(title: Text('ترتيب الحروف ضد ${widget.opponentName}')),
        body: Stack(
          children: [
            const GeoPattern(color: Color(0x14F3D98B)),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'رتّب الحروف التالية لتكوين الكلمة الصحيحة:',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  GoldCard(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _scrambled.isEmpty ? 'جاري تحضير الكلمة...' : _scrambled,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: kRoyal,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _ctrl,
                    textAlign: TextAlign.center,
                    decoration: iqInput('اكتب الكلمة المرتبة هنا...'),
                    onSubmitted: (_) => _checkGuess(),
                  ),
                  const SizedBox(height: 16),
                  GradientButton(label: 'تحقق من الإجابة', onPressed: _checkGuess),
                ],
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
                        _winner == LocalStore.personalNumber
                            ? 'أحسنت! سبقت صديقك وفزت!'
                            : 'سبقك ${widget.opponentName}! الكلمة: $_targetWord',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: kGold,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 24),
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