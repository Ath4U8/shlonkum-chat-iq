import 'dart:async';
import 'package:flutter/material.dart';
import '../mam.dart'; // تأكد من المسار الصحيح للملف الرئيسي

/// القالب الأساسي لجميع الألعاب التي تدعم اللعب المتعدد
abstract class MultiplayerGameScreen extends StatefulWidget {
  final String challengeId;
  final bool isChallenger;
  final String opponentNumber;
  final String opponentName;
  final String opponentPhoto;

  const MultiplayerGameScreen({
    super.key,
    required this.challengeId,
    required this.isChallenger,
    required this.opponentNumber,
    required this.opponentName,
    this.opponentPhoto = '',
  });
}

abstract class MultiplayerGameScreenState<T extends MultiplayerGameScreen> extends State<T> {
  bool _isLoading = true;
  Map<String, dynamic>? _challenge;
  Timer? _pollingTimer;

  @override
  void initState() {
    super.initState();
    _startSubscription();
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }

  /// بدء الاشتراك في تحديثات اللعبة (Realtime عبر Polling حالياً)
  void _startSubscription() {
    ApiClient.subscribeToChallenge(
      widget.challengeId,
      (data) {
        if (mounted) {
          setState(() {
            _challenge = data;
            _isLoading = false;
          });
          onChallengeUpdated(data);
        }
      },
      () => _snack('خطأ في الاتصال بالخادم'),
    );
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  /// يتم استدعاؤها عند وصول تحديثات من الخادم
  void onChallengeUpdated(Map<String, dynamic> data);

  /// تسجيل حركة جديدة
  Future<void> sendMove(Map<String, dynamic> moveData, Map<String, dynamic> gameData, String nextTurn) async {
    try {
      await ApiClient.makeMove(
        challengeId: widget.challengeId,
        playerNumber: LocalStore.personalNumber,
        moveData: moveData,
        turnNumber: (_challenge?['game_moves']?.length ?? 0) + 1,
        updatedGameData: gameData,
        nextTurn: nextTurn,
      );
    } catch (e) {
      _snack('فشل إرسال الحركة');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: kNight,
        body: const Center(child: CircularProgressIndicator(color: kGold)),
      );
    }
    return buildGameContent(context, _challenge!);
  }

  /// يتم تنفيذ واجهة اللعبة هنا في الكلاس المشتق
  Widget buildGameContent(BuildContext context, Map<String, dynamic> challenge);
}
