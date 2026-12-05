import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:vitality_assist/models/chat_message.dart';
import 'package:vitality_assist/models/chat_models.dart';
import 'package:vitality_assist/models/clinical_parameter.dart';
import 'package:vitality_assist/models/profile.dart';
import 'package:vitality_assist/providers/chat_provider.dart';
import 'package:vitality_assist/providers/profile_provider.dart';
import 'package:vitality_assist/screens/profile/profile_screen.dart';
import 'package:vitality_assist/services/chat_service.dart';
import 'package:vitality_assist/services/proposal_service.dart';
import 'package:vitality_assist/utils/clinical_bounds.dart';

class _StubProfileProvider extends ChangeNotifier implements ProfileProvider {
  _StubProfileProvider(this._stubProfile);

  final Profile _stubProfile;

  @override
  Profile? get profile => _stubProfile;

  @override
  bool get isLoggedIn => true;

  @override
  bool get aiHealthConsent => _stubProfile.aiHealthConsent;

  @override
  bool get hasLoaded => true;

  @override
  bool get isLoading => false;

  @override
  bool get loadFailed => false;

  @override
  String? get errorMessage => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CapturingChatService extends ChatService {
  final List<ChatRequest> capturedRequests = [];

  @override
  Stream<Map<String, dynamic>> streamMessage(ChatRequest request) async* {
    capturedRequests.add(request);
    yield {'type': 'delta', 'text': 'Risposta test'};
    yield {
      'type': 'done',
      'reply': 'Risposta test',
      'session_id': 42,
      'user_message_id': 100,
      'assistant_message_id': 101,
      'proposed_entries': const [],
      'is_emergency': false,
      'guardrail_category': 'in_topic',
    };
  }
}

class _NoopProposalService implements ProposalService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('BMI senza etichette stigmatizzanti', () {
    test('Profile.bmi calcola correttamente il valore numerico senza eccezioni', () {
      final p = Profile(
        id: 'u1',
        name: 'Mario',
        surname: 'Rossi',
        birth: DateTime(1965, 4, 12),
        email: 'mario@example.com',
        phone: '3331234567',
        peso: 118.0,
        altezza: 170,
        sesso: 'maschio',
      );
      expect(p.bmi, closeTo(40.83, 0.05));

      final zeroProfile = p.copyWith(peso: 0, altezza: 0);
      expect(zeroProfile.bmi, 0);
    });

    testWidgets('ProfileScreen mostra solo BMI numerico in kg/m² e nessuna etichetta clinica',
        (tester) async {
      final highBmiProfile = Profile(
        id: 'u1',
        name: 'Mario',
        surname: 'Rossi',
        birth: DateTime(1965, 4, 12),
        email: 'mario@example.com',
        phone: '3331234567',
        peso: 118.0,
        altezza: 170,
        sesso: 'maschio',
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<ProfileProvider>.value(
          value: _StubProfileProvider(highBmiProfile),
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Verifica presenza del BMI numerico con unità neutra kg/m²
      expect(find.text('BMI'), findsOneWidget);
      expect(find.textContaining('40.8 kg/m²', findRichText: true), findsOneWidget);

      // Verifica assenza totale di appellativi stigmatizzanti
      for (final forbidden in const ['Obesità', 'Obeso', 'Sovrappeso', 'Sottopeso', 'Normale']) {
        expect(find.textContaining(forbidden, findRichText: true), findsNothing);
      }
    });
  });

  group('Vincoli unificati FE / BE / DB (ClinicalBounds & ClinicalParameterType)', () {
    test('Glicemia: valida 20..800 mg/dL, rifiuta fuori range e negativi', () {
      expect(ClinicalBounds.validateGlucose(20), isNull);
      expect(ClinicalBounds.validateGlucose(125.5), isNull);
      expect(ClinicalBounds.validateGlucose(800), isNull);
      expect(ClinicalBounds.validateGlucoseText('110,5'), isNull);

      expect(ClinicalBounds.validateGlucose(null), isNotNull);
      expect(ClinicalBounds.validateGlucose(-10), isNotNull);
      expect(ClinicalBounds.validateGlucose(19.9), isNotNull);
      expect(ClinicalBounds.validateGlucose(800.1), isNotNull);
      expect(ClinicalBounds.validateGlucose(900), isNotNull);
      expect(ClinicalBounds.validateGlucoseText('1000'), isNotNull);
    });

    test('Pressione: sistolica 50..300, diastolica 30..200 e sistolica > diastolica', () {
      expect(ClinicalBounds.validatePressure(50, 30), isNull);
      expect(ClinicalBounds.validatePressure(120, 80), isNull);
      expect(ClinicalBounds.validatePressure(300, 200), isNull);
      expect(ClinicalBounds.validatePressureString('130/85'), isNull);
      expect(ClinicalBounds.validatePressureString('280 / 180'), isNull);
      expect(ClinicalBounds.validatePressureString('125-80'), isNull);
      expect(ClinicalBounds.parsePressureString('125-80'), (systolic: 125, diastolic: 80));
      expect(ClinicalBounds.parsePressureString('130 / 85'), (systolic: 130, diastolic: 85));
      expect(ClinicalBounds.parsePressureString('120'), isNull);

      expect(ClinicalBounds.validatePressure(49, 30), isNotNull);
      expect(ClinicalBounds.validatePressure(301, 120), isNotNull);
      expect(ClinicalBounds.validatePressure(120, 29), isNotNull);
      expect(ClinicalBounds.validatePressure(220, 201), isNotNull);
      expect(ClinicalBounds.validatePressure(120, 120), isNotNull);
      expect(ClinicalBounds.validatePressure(80, 120), isNotNull);
      expect(ClinicalBounds.validatePressureString('80/120'), isNotNull);
      expect(ClinicalBounds.validatePressureString('310/90'), isNotNull);
      expect(ClinicalBounds.validatePressureString('120'), isNotNull);
    });

    test('Esami clinici: limiti positivi e allineati 1:1 con BE e DB (nessun -500)', () {
      final expectedRanges = <ClinicalParameterType, (double, double)>{
        ClinicalParameterType.hba1c: (3.0, 22.0),
        ClinicalParameterType.egfr: (1.0, 200.0),
        ClinicalParameterType.uacr: (0.0, 10000.0),
        ClinicalParameterType.totalCholesterol: (40.0, 600.0),
        ClinicalParameterType.hdl: (10.0, 150.0),
        ClinicalParameterType.ldl: (10.0, 450.0),
        ClinicalParameterType.triglycerides: (20.0, 3000.0),
      };

      for (final entry in expectedRanges.entries) {
        final type = entry.key;
        final (minVal, maxVal) = entry.value;
        expect(type.min, minVal, reason: '${type.dbCode} min mismatch');
        expect(type.max, maxVal, reason: '${type.dbCode} max mismatch');
        expect(type.isInRange(minVal), isTrue, reason: '${type.dbCode} min must be valid');
        expect(type.isInRange(maxVal), isTrue, reason: '${type.dbCode} max must be valid');
        expect(type.isInRange(-1), isFalse, reason: '${type.dbCode} negative must be rejected');
        expect(type.isInRange(-500), isFalse, reason: '${type.dbCode} -500 must be rejected');
        expect(type.isInRange(minVal - 0.1), isFalse, reason: '${type.dbCode} below min');
        expect(type.isInRange(maxVal + 0.1), isFalse, reason: '${type.dbCode} above max');
      }
    });

    test('Profilo, pasti e attività rispettano i limiti unificati', () {
      expect(ClinicalBounds.validateWeight(20), isNull);
      expect(ClinicalBounds.validateWeight(300), isNull);
      expect(ClinicalBounds.validateWeight(19.9), isNotNull);
      expect(ClinicalBounds.validateWeight(300.1), isNotNull);

      expect(ClinicalBounds.validateHeight(50), isNull);
      expect(ClinicalBounds.validateHeight(250), isNull);
      expect(ClinicalBounds.validateHeight(49), isNotNull);
      expect(ClinicalBounds.validateHeight(251), isNotNull);

      expect(ClinicalBounds.validateMealCalories(0), isNull);
      expect(ClinicalBounds.validateMealCalories(10000), isNull);
      expect(ClinicalBounds.validateMealCalories(-1), isNotNull);
      expect(ClinicalBounds.validateMealCalories(10001), isNotNull);

      expect(ClinicalBounds.validateMealCarbs(0), isNull);
      expect(ClinicalBounds.validateMealCarbs(1000), isNull);
      expect(ClinicalBounds.validateMealCarbs(null, optional: true), isNull);
      expect(ClinicalBounds.validateMealCarbs(-1), isNotNull);
      expect(ClinicalBounds.validateMealCarbs(1001), isNotNull);

      expect(ClinicalBounds.validateActivityDuration(1), isNull);
      expect(ClinicalBounds.validateActivityDuration(1440), isNull);
      expect(ClinicalBounds.validateActivityDuration(0), isNotNull);
      expect(ClinicalBounds.validateActivityDuration(1441), isNotNull);

      expect(ClinicalBounds.validateActivitySteps(0), isNull);
      expect(ClinicalBounds.validateActivitySteps(200000), isNull);
      expect(ClinicalBounds.validateActivitySteps(-1), isNotNull);
      expect(ClinicalBounds.validateActivitySteps(200001), isNotNull);
    });
  });

  group('Flag voce vs chat scritta (inputMode)', () {
    test('ChatRequest serializza correttamente input_mode (text/voice)', () {
      final defaultReq = ChatRequest(message: 'Ciao');
      expect(defaultReq.toJson()['input_mode'], 'text');

      final voiceReq = ChatRequest(message: 'Ho misurato la glicemia', inputMode: 'voice');
      expect(voiceReq.toJson()['input_mode'], 'voice');

      final fallbackReq = ChatRequest(message: 'Ciao', inputMode: 'altro');
      expect(fallbackReq.toJson()['input_mode'], 'text');
    });

    test('ChatMessage.fromBackend deserializza input_mode solo per role user', () {
      final voiceMsg = ChatMessage.fromBackend({
        'id': 10,
        'role': 'user',
        'content': 'Ho camminato 30 minuti',
        'input_mode': 'voice',
        'created_at': '2026-12-05T10:00:00Z',
      });
      expect(voiceMsg.inputMode, 'voice');
      expect(voiceMsg.isVoice, isTrue);

      final textMsg = ChatMessage.fromBackend({
        'id': 11,
        'role': 'user',
        'content': 'GLICEMIA 110',
        'input_mode': 'text',
        'created_at': '2026-12-05T10:01:00Z',
      });
      expect(textMsg.inputMode, 'text');
      expect(textMsg.isVoice, isFalse);

      final asstMsg = ChatMessage.fromBackend({
        'id': 12,
        'role': 'assistant',
        'content': 'Ottimo valore!',
        'input_mode': 'voice', // ignorato per assistant
        'created_at': '2026-12-05T10:01:05Z',
      });
      expect(asstMsg.inputMode, isNull);
      expect(asstMsg.isVoice, isFalse);
    });

    test('ChatProvider.sendMessage propaga inputMode (voice e text) al backend e allo stato locale',
        () async {
      final chatService = _CapturingChatService();
      final provider = ChatProvider(
        chatService: chatService,
        proposalService: _NoopProposalService(),
      );

      final okVoice = await provider.sendMessage('Ho mangiato pasta', inputMode: 'voice');
      expect(okVoice, isTrue);
      expect(chatService.capturedRequests.length, 1);
      expect(chatService.capturedRequests.first.inputMode, 'voice');
      expect(provider.messages.first.isVoice, isTrue);
      expect(provider.messages.first.inputMode, 'voice');

      final okText = await provider.sendMessage('Grazie!', inputMode: 'text');
      expect(okText, isTrue);
      expect(chatService.capturedRequests.length, 2);
      expect(chatService.capturedRequests.last.inputMode, 'text');
      expect(provider.messages[2].isVoice, isFalse);
      expect(provider.messages[2].inputMode, 'text');
    });
  });
}
