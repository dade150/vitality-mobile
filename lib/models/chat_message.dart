// lib/models/chat_message.dart
import 'chat_models.dart';
import 'proposed_entry.dart';

class ChatMessage {
  final String id;
  final String text;
  final bool isUser;
  final DateTime time;
  final List<ProposedEntry> proposedEntries;
  final String? attachmentKind;
  final String? attachmentFileName;
  final bool isStreaming;
  final bool isEmergency;
  final String? guardrailCategory;
  final ChatSuggestedAction? suggestedAction;

  /// Modalità di inserimento per i messaggi utente (`'voice'` o `'text'`; `null` per l'assistente).
  final String? inputMode;

  bool get isVoice => inputMode == 'voice';

  ChatMessage({
    String? id,
    required this.text,
    required this.isUser,
    required this.time,
    this.proposedEntries = const [],
    this.attachmentKind,
    this.attachmentFileName,
    this.isStreaming = false,
    this.isEmergency = false,
    this.guardrailCategory,
    this.suggestedAction,
    this.inputMode,
  }) : id = id ?? 'msg_${DateTime.now().microsecondsSinceEpoch}';

  ChatMessage copyWith({
    String? id,
    String? text,
    bool? isUser,
    DateTime? time,
    List<ProposedEntry>? proposedEntries,
    String? attachmentKind,
    String? attachmentFileName,
    bool? isStreaming,
    bool? isEmergency,
    String? guardrailCategory,
    ChatSuggestedAction? suggestedAction,
    String? inputMode,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      text: text ?? this.text,
      isUser: isUser ?? this.isUser,
      time: time ?? this.time,
      proposedEntries: proposedEntries ?? this.proposedEntries,
      attachmentKind: attachmentKind ?? this.attachmentKind,
      attachmentFileName: attachmentFileName ?? this.attachmentFileName,
      isStreaming: isStreaming ?? this.isStreaming,
      isEmergency: isEmergency ?? this.isEmergency,
      guardrailCategory: guardrailCategory ?? this.guardrailCategory,
      suggestedAction: suggestedAction ?? this.suggestedAction,
      inputMode: inputMode ?? this.inputMode,
    );
  }

  List<ProposedEntry> get visibleProposals =>
      proposedEntries.where((p) => p.status != ProposalStatus.dismissed).toList();

  factory ChatMessage.fromBackend(Map<String, dynamic> json) {
    final role = (json['role'] ?? json['sender'] ?? 'user').toString().toLowerCase();
    final isUser = role == 'user';
    final text = (json['content'] ?? json['text'] ?? json['message'] ?? '').toString();
    final createdAt = json['created_at'] != null
        ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
        : DateTime.now();

    final rawProposals = json['proposed_entries'];
    final proposals = <ProposedEntry>[];
    if (rawProposals is List) {
      for (final p in rawProposals) {
        if (p is Map<String, dynamic>) {
          final entry = ProposedEntry.fromJson(p);
          if (entry != null) proposals.add(entry);
        }
      }
    }

    String? attachmentKind;
    String? attachmentFileName;
    if (json['attachment_kind'] != null) {
      attachmentKind = json['attachment_kind']?.toString();
    } else if (json['attachment_info'] is Map) {
      final info = json['attachment_info'] as Map;
      attachmentKind = info['kind']?.toString();
      attachmentFileName = info['file_name']?.toString() ?? info['filename']?.toString();
    } else if (json['attachment'] is Map) {
      final att = json['attachment'] as Map;
      attachmentKind = att['kind']?.toString();
      attachmentFileName = att['file_name']?.toString() ?? att['filename']?.toString();
    }

    final isEmergency = json['is_emergency'] == true;
    final guardrailCategory = json['guardrail_category']?.toString();
    final suggestedAction = ChatSuggestedAction.tryFromJson(json['suggested_action']);
    final rawInputMode = json['input_mode']?.toString().trim().toLowerCase();
    final inputMode = (isUser && (rawInputMode == 'voice' || rawInputMode == 'text'))
        ? rawInputMode
        : null;

    return ChatMessage(
      id: json['id']?.toString(),
      text: text,
      isUser: isUser,
      time: createdAt,
      proposedEntries: proposals,
      attachmentKind: attachmentKind,
      attachmentFileName: attachmentFileName,
      isEmergency: isEmergency,
      guardrailCategory: guardrailCategory,
      suggestedAction: suggestedAction,
      inputMode: inputMode,
    );
  }
}
