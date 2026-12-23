import '../../../shared/models/models.dart';

/// Typed views over the `/interviews` API (see backend/src/modules/interviews).
class InterviewQuestion {
  const InterviewQuestion({
    required this.topic,
    required this.label,
    required this.text,
    required this.hint,
    required this.followUp,
  });
  final String topic, label, text, hint;
  final bool followUp;

  factory InterviewQuestion.fromJson(Json j) => InterviewQuestion(
    topic: j['topic'] as String? ?? '',
    label: j['label'] as String? ?? '',
    text: j['text'] as String? ?? '',
    hint: j['hint'] as String? ?? '',
    followUp: j['followUp'] as bool? ?? false,
  );
}

class InterviewTurn {
  const InterviewTurn({
    required this.topic,
    required this.label,
    required this.question,
    required this.answer,
    required this.followUp,
    required this.skipped,
  });
  final String topic, label, question;
  final String? answer;
  final bool followUp, skipped;

  bool get isOpen => answer == null && !skipped;

  factory InterviewTurn.fromJson(Json j) => InterviewTurn(
    topic: j['topic'] as String? ?? '',
    label: j['label'] as String? ?? j['topic'] as String? ?? '',
    question: j['question'] as String? ?? '',
    answer: j['answer'] as String?,
    followUp: j['followUp'] as bool? ?? false,
    skipped: j['skipped'] as bool? ?? false,
  );
}

class TopicResult {
  const TopicResult({
    required this.key,
    required this.label,
    required this.score,
    required this.maxScore,
    required this.answered,
    required this.feedback,
  });
  final String key, label, feedback;
  final double score;
  final int maxScore;
  final bool answered;

  factory TopicResult.fromJson(Json j) => TopicResult(
    key: j['key'] as String? ?? '',
    label: j['label'] as String? ?? '',
    score: (j['score'] as num? ?? 0).toDouble(),
    maxScore: (j['maxScore'] as num? ?? 10).toInt(),
    answered: j['answered'] as bool? ?? false,
    feedback: j['feedback'] as String? ?? '',
  );
}

class InterviewReport {
  const InterviewReport({
    required this.overallScore,
    required this.label,
    required this.summary,
    required this.topics,
    required this.strengths,
    required this.improvements,
    required this.disclaimer,
  });
  final int overallScore;
  final String label, summary, disclaimer;
  final List<TopicResult> topics;
  final List<String> strengths, improvements;

  static List<String> _strings(Object? v) =>
      (v as List? ?? const []).whereType<String>().toList();

  factory InterviewReport.fromJson(Json j) => InterviewReport(
    overallScore: (j['overallScore'] as num? ?? 0).toInt(),
    label: j['label'] as String? ?? '',
    summary: j['summary'] as String? ?? '',
    topics: (j['topics'] as List? ?? const [])
        .whereType<Json>()
        .map(TopicResult.fromJson)
        .toList(),
    strengths: _strings(j['strengths']),
    improvements: _strings(j['improvements']),
    disclaimer: j['disclaimer'] as String? ?? '',
  );
}

class Interview {
  const Interview({
    required this.id,
    required this.status,
    required this.turns,
    required this.currentQuestion,
    required this.answeredTopics,
    required this.totalTopics,
    required this.report,
    required this.applicableTopics,
    required this.applied,
    required this.createdAt,
  });
  final String id, status;
  final List<InterviewTurn> turns;
  final InterviewQuestion? currentQuestion;
  final int answeredTopics, totalTopics;
  final InterviewReport? report;
  final List<String> applicableTopics;
  final bool applied;
  final DateTime? createdAt;

  bool get completed => status == 'COMPLETED';
  double get progress =>
      totalTopics == 0 ? 0 : (answeredTopics / totalTopics).clamp(0, 1);

  /// Turns the founder has already responded to (the open question is shown separately).
  List<InterviewTurn> get history => turns.where((t) => !t.isOpen).toList();

  factory Interview.fromJson(Json j) => Interview(
    id: j['id'] as String,
    status: j['status'] as String? ?? 'IN_PROGRESS',
    turns: (j['turns'] as List? ?? const [])
        .whereType<Json>()
        .map(InterviewTurn.fromJson)
        .toList(),
    currentQuestion: j['currentQuestion'] is Json
        ? InterviewQuestion.fromJson(j['currentQuestion'] as Json)
        : null,
    answeredTopics: (j['answeredTopics'] as num? ?? 0).toInt(),
    totalTopics: (j['totalTopics'] as num? ?? 9).toInt(),
    report: j['report'] is Json
        ? InterviewReport.fromJson(j['report'] as Json)
        : null,
    applicableTopics: (j['applicableFields'] as List? ?? const [])
        .whereType<String>()
        .toList(),
    applied: j['appliedAt'] != null,
    createdAt: DateTime.tryParse(j['createdAt'] as String? ?? ''),
  );
}

/// Startup profile field that each interview topic can fill (mirrors the backend mapping).
const interviewProfileFields = {
  'problem': 'Problem',
  'customer': 'Target customers',
  'solution': 'Solution',
  'market': 'Target market',
  'business_model': 'Business model',
  'competition': 'Competitors',
  'team': 'Founder introduction',
};
