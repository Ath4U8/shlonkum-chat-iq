import 'dart:async';
import 'package:flutter/material.dart';
import '../mam.dart';
import 'multiplayer_game_screen.dart';

class TriviaMultiplayer extends MultiplayerGameScreen {
  const TriviaMultiplayer({
    super.key,
    required super.challengeId,
    required super.isChallenger,
    required super.opponentNumber,
    required super.opponentName,
    super.opponentPhoto,
  });

  @override
  State<TriviaMultiplayer> createState() => _TriviaMultiplayerState();
}

class _TriviaMultiplayerState extends MultiplayerGameScreenState<TriviaMultiplayer> {
  List<Map<String, dynamic>> _questions = [];
  int _currentIndex = 0;
  int _myScore = 0;
  int _oppScore = 0;
  int _timeLeft = 15;
  Timer? _timer;
  bool _answered = false;
  String _selectedOption = '';
  bool _gameOver = false;

  @override
  void initState() {
    super.initState();
    _loadQuestions();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // تحميل الأسئلة الـ 10 المختارة لهذا التحدي
  Future<void> _loadQuestions() async {
    try {
      final challenge = await ApiClient.getChallenge(widget.challengeId);
      final List<dynamic> qIds = challenge?['game_data']['q_ids'] ?? [];
      
      if (qIds.isEmpty && widget.isChallenger) {
        // إذا كنت المتحدي ولم يتم اختيار أسئلة بعد، اختر 10 عشوائية
        final allQ = await ApiClient.getRows('questions', {'select': 'id', 'limit': '100'});
        final randomIds = (allQ..shuffle()).take(10).map((e) => e['id']).toList();
        await ApiClient.updateRows('game_challenges', {'id': 'eq.${widget.challengeId}'}, {
          'game_data': {'q_ids': randomIds, 'scores': {LocalStore.personalNumber: 0, widget.opponentNumber: 0}}
        });
        _loadQuestions(); // إعادة التحميل بعد التحديث
        return;
      }

      final res = await ApiClient.getRows('questions', {
        'id': 'in.(${qIds.join(',')})'
      });
      
      if (mounted) {
        setState(() {
          _questions = res.cast<Map<String, dynamic>>();
          _startTimer();
        });
      }
    } catch (e) {
      print("Error loading questions: $e");
    }
  }

  void _startTimer() {
    _timer?.cancel();
    _timeLeft = 15;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_timeLeft > 0) {
        setState(() => _timeLeft--);
      } else {
        _onTimeOut();
      }
    });
  }

  void _onTimeOut() {
    if (!_answered) _submitAnswer('');
  }

  @override
  void onChallengeUpdated(Map<String, dynamic> data) {
    final gameData = data['game_data'] as Map<String, dynamic>;
    final scores = gameData['scores'] as Map<String, dynamic>? ?? {};
    
    setState(() {
      _myScore = scores[LocalStore.personalNumber] ?? 0;
      _oppScore = scores[widget.opponentNumber] ?? 0;
      
      // التزامن: إذا أجاب الطرفان، انتقل للسؤال التالي
      final answers = gameData['answers'] ?? {};
      final currentAnswers = answers['$_currentIndex'] ?? {};
      if (currentAnswers.length == 2 && _answered) {
        _nextQuestion();
      }
    });

    if (data['status'] == 'finished') {
      setState(() => _gameOver = true);
    }
  }

  void _submitAnswer(String option) async {
    if (_answered) return;
    setState(() {
      _answered = true;
      _selectedOption = option;
    });

    bool isCorrect = option == _questions[_currentIndex]['correct'];
    int points = isCorrect ? (10 + _timeLeft) : 0;
    
    final newScore = _myScore + points;

    // تحديث السيرفر بالحركة
    final challenge = await ApiClient.getChallenge(widget.challengeId);
    Map<String, dynamic> gameData = Map.from(challenge?['game_data'] ?? {});
    
    Map<String, dynamic> answers = Map.from(gameData['answers'] ?? {});
    Map<String, dynamic> currentQ = Map.from(answers['$_currentIndex'] ?? {});
    currentQ[LocalStore.personalNumber] = {'correct': isCorrect, 'score': points};
    answers['$_currentIndex'] = currentQ;
    
    Map<String, dynamic> scores = Map.from(gameData['scores'] ?? {});
    scores[LocalStore.personalNumber] = newScore;

    gameData['answers'] = answers;
    gameData['scores'] = scores;

    if (_currentIndex == 9 && currentQ.length == 2) {
      // إذا كان السؤال الأخير، أنهِ التحدي
      String winner = _myScore > _oppScore ? LocalStore.personalNumber : widget.opponentNumber;
      if (_myScore == _oppScore) winner = 'draw';
      await ApiClient.finishChallenge(challengeId: widget.challengeId, winnerNumber: winner, finalGameData: gameData);
    } else {
      await ApiClient.makeMove(
        challengeId: widget.challengeId,
        playerNumber: LocalStore.personalNumber,
        moveData: {'q': _currentIndex, 'ans': option},
        turnNumber: _currentIndex,
        updatedGameData: gameData,
        nextTurn: widget.opponentNumber
      );
    }
  }

  void _nextQuestion() {
    if (_currentIndex < 9) {
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) {
          setState(() {
            _currentIndex++;
            _answered = false;
            _selectedOption = '';
            _startTimer();
          });
        }
      });
    }
  }

  @override
  Widget buildGameContent(BuildContext context, Map<String, dynamic> challenge) {
    if (_questions.isEmpty) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final q = _questions[_currentIndex];

    return Scaffold(
      backgroundColor: kNight,
      appBar: iqAppBar(
        title: Text('سؤال ${_currentIndex + 1} من 10'),
        actions: [
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: CircleAvatar(backgroundColor: kGold, child: Text('$_timeLeft', style: const TextStyle(color: kNight, fontWeight: FontWeight.bold))),
          )
        ],
      ),
      body: Stack(
        children: [
          const GeoPattern(color: Color(0x14F3D98B), cell: 54),
          Column(
            children: [
              _buildScoreBoard(),
              Expanded(child: _buildQuestionUI(q)),
            ],
          ),
          if (_gameOver) _buildResultOverlay(),
        ],
      ),
    );
  }

  Widget _buildScoreBoard() {
    return Container(
      padding: const EdgeInsets.all(15),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _scorePill(LocalStore.name, _myScore, true),
          const Text('VS', style: TextStyle(color: kGold, fontWeight: FontWeight.bold)),
          _scorePill(widget.opponentName, _oppScore, false),
        ],
      ),
    );
  }

  Widget _scorePill(String name, int score, bool isMe) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
      decoration: BoxDecoration(color: isMe ? kRoyal : Colors.grey[800], borderRadius: BorderRadius.circular(20), border: Border.all(color: kGold, width: 1)),
      child: Column(children: [
        Text(name, style: const TextStyle(color: Colors.white, fontSize: 12)),
        Text('$score', style: const TextStyle(color: kGold, fontWeight: FontWeight.bold, fontSize: 18)),
      ]),
    );
  }

  Widget _buildQuestionUI(Map<String, dynamic> q) {
    List<String> options = [q['correct'], q['wrong1'], q['wrong2'], q['wrong3']];
    // ملاحظة: يفضل خلط الخيارات في السيرفر أو عند التحميل لأول مرة
    
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          GoldCard(
            padding: const EdgeInsets.all(20),
            child: Text(q['question'], textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: kNight)),
          ),
          const SizedBox(height: 30),
          for (var opt in options) _optionButton(opt, q['correct']),
        ],
      ),
    );
  }

  Widget _optionButton(String text, String correct) {
    Color btnColor = Colors.white;
    if (_answered) {
      if (text == correct) btnColor = Colors.green[100]!;
      else if (text == _selectedOption) btnColor = Colors.red[100]!;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PressScale(
        onTap: _answered ? null : () => _submitAnswer(text),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: btnColor,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: _answered && text == correct ? Colors.green : kGold, width: 2),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 4)]
          ),
          child: Text(text, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.bold, color: kNight)),
        ),
      ),
    );
  }

  Widget _buildResultOverlay() {
    bool win = _myScore > _oppScore;
    return Container(
      color: Colors.black90,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.emoji_events, color: kGold, size: 100),
            Text(win ? 'مبروووك الفوز!' : 'حظ أوفر المرة القادمة', style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold)),
            Text('نتيجتك: $_myScore | نتيحة الخصم: $_oppScore', style: const TextStyle(color: kGoldLight)),
            const SizedBox(height: 30),
            ElevatedButton(onPressed: () => Navigator.pop(context), child: const Text('العودة للقائمة')),
          ],
        ),
      ),
    );
  }
}
