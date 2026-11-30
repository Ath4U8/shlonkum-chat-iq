import 'package:flutter/material.dart';
import '../mam.dart';
import 'multiplayer_game_screen.dart';

class WordChainMultiplayer extends MultiplayerGameScreen {
  const WordChainMultiplayer({
    super.key,
    required super.challengeId,
    required super.isChallenger,
    required super.opponentNumber,
    required super.opponentName,
    super.opponentPhoto,
  });

  @override
  State<WordChainMultiplayer> createState() => _WordChainMultiplayerState();
}

class _WordChainMultiplayerState
    extends MultiplayerGameScreenState<WordChainMultiplayer> {
  final _ctrl = TextEditingController();
  List<String> _words = [];
  bool _isMyTurn = false;
  String _winner = '';
  bool _sending = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  void onChallengeUpdated(Map<String, dynamic> data) {
    final raw = data['game_data'];
    final gd = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    final list = gd['words'] is List ? List.from(gd['words']) : [];

    setState(() {
      _words = list.map((e) => e.toString()).toList();
      _isMyTurn =
          (data['current_turn']?.toString() ?? '') == LocalStore.personalNumber;
      _winner = (data['winner_number'] ?? '').toString();
    });
  }

  String _requiredLetter() {
    if (_words.isEmpty) return '';
    final last = _words.last.trim();
    return last.isEmpty ? '' : last[last.length - 1];
  }

  Future<void> _submitWord() async {
    if (!_isMyTurn || _sending || _winner.isNotEmpty) return;
    final word = _ctrl.text.trim();
    if (word.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اكتب كلمة من حرفين على الأقل')),
      );
      return;
    }
    if (_words.contains(word)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('هذه الكلمة مستخدمة مسبقاً!')),
      );
      return;
    }
    final req = _requiredLetter();
    if (req.isNotEmpty && !word.startsWith(req)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('يجب أن تبدأ الكلمة بحرف ($req)')),
      );
      return;
    }

    setState(() => _sending = true);
    _ctrl.clear();
    try {
      final updated = [..._words, word];
      if (updated.length >= 12) {
        await ApiClient.finishChallenge(
          challengeId: widget.challengeId,
          winnerNumber: LocalStore.personalNumber,
          finalGameData: {'words': updated},
        );
      } else {
        await sendMove(
          {'word': word},
          {'words': updated},
          widget.opponentNumber,
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget buildGameContent(
    BuildContext context,
    Map<String, dynamic> challenge,
  ) {
    final req = _requiredLetter();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: kNight,
        appBar: iqAppBar(title: Text('لعبة الحبل ضد ${widget.opponentName}')),
        body: Stack(
          children: [
            const GeoPattern(color: Color(0x14F3D98B)),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  GoldCard(
                    child: Column(
                      children: [
                        Text(
                          _isMyTurn
                              ? (req.isEmpty
                                  ? 'دورك! اكتب أول كلمة'
                                  : 'دورك! اكتب كلمة تبدأ بحرف: $req')
                              : 'انتظر دور ${widget.opponentName}...',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: kRoyal,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'عدد الكلمات: ${_words.length} / 12',
                          style: const TextStyle(color: Colors.black54),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: ListView.builder(
                      itemCount: _words.length,
                      itemBuilder: (_, i) => Card(
                        color: Colors.white.withOpacity(0.12),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: kGold,
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(color: kNight),
                            ),
                          ),
                          title: Text(
                            _words[i],
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_isMyTurn && _winner.isEmpty)
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _ctrl,
                            decoration: iqInput('اكتب الكلمة هنا...'),
                            onSubmitted: (_) => _submitWord(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: _sending ? null : _submitWord,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: kGold,
                            foregroundColor: kNight,
                          ),
                          child: const Text('إرسال'),
                        ),
                      ],
                    ),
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
                            ? 'مبروك الفوز!'
                            : 'فاز ${widget.opponentName}!',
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