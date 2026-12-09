// Immutable, strongly-typed API models (hand-written fromJson; no codegen step required).
import 'package:flutter/foundation.dart';

typedef Json = Map<String, dynamic>;

double? _d(Object? v) => v == null ? null : (v as num).toDouble();
int? _i(Object? v) => v == null ? null : (v as num).toInt();
DateTime? _dt(Object? v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();
List<String> _sl(Object? v) =>
    v == null ? const [] : (v as List).map((e) => e.toString()).toList();
List<T> _ol<T>(Object? v, T Function(Json) f) =>
    v == null ? const [] : (v as List).map((e) => f(e as Json)).toList();

enum UserRole {
  founder('FOUNDER', 'Founder'),
  investor('INVESTOR', 'Investor'),
  mentor('MENTOR', 'Mentor'),
  admin('ADMIN', 'Admin');

  const UserRole(this.api, this.label);
  final String api;
  final String label;
  static UserRole? parse(Object? v) =>
      v == null ? null : UserRole.values.firstWhere((r) => r.api == v);
}

const fundingStages = {
  'IDEA': 'Idea',
  'PRE_SEED': 'Pre-seed',
  'SEED': 'Seed',
  'SERIES_A': 'Series A',
  'SERIES_B_PLUS': 'Series B+',
};
const investorTypes = {
  'ANGEL': 'Angel investor',
  'VENTURE_CAPITAL': 'Venture capitalist',
  'MICRO_VC': 'Micro VC',
  'CORPORATE_VC': 'Corporate VC',
  'ACCELERATOR': 'Accelerator',
  'INCUBATOR': 'Incubator',
};
const productStatuses = {
  'CONCEPT': 'Concept',
  'PROTOTYPE': 'Prototype',
  'MVP': 'MVP',
  'LAUNCHED': 'Launched',
  'SCALING': 'Scaling',
};
const visibilityLabels = {
  'PUBLIC': 'Everyone',
  'MATCHES_ONLY': 'Matches only',
  'PRIVATE': 'Only me',
};

@immutable
class Industry {
  const Industry(this.slug, this.name);
  final String slug;
  final String name;
  factory Industry.fromJson(Json j) =>
      Industry(j['slug'] as String, j['name'] as String);
}

@immutable
class Account {
  const Account({
    required this.id,
    required this.email,
    required this.fullName,
    this.role,
    required this.emailVerified,
    this.avatarUrl,
    this.headline,
    this.bio,
    this.location,
    this.linkedinUrl,
    this.website,
    required this.profileCompleted,
    required this.discoverable,
    required this.showOnlineStatus,
    required this.showReadReceipts,
    required this.aiProcessingConsent,
    required this.hasPassword,
    required this.isDemo,
  });

  final String id, email, fullName;
  final UserRole? role;
  final bool emailVerified,
      profileCompleted,
      discoverable,
      showOnlineStatus,
      showReadReceipts,
      aiProcessingConsent,
      hasPassword,
      isDemo;
  final String? avatarUrl, headline, bio, location, linkedinUrl, website;

  factory Account.fromJson(Json j) {
    final p = (j['privacy'] as Json?) ?? const {};
    return Account(
      id: j['id'] as String,
      email: j['email'] as String,
      fullName: j['fullName'] as String,
      role: UserRole.parse(j['role']),
      emailVerified: j['emailVerified'] as bool? ?? false,
      avatarUrl: j['avatarUrl'] as String?,
      headline: j['headline'] as String?,
      bio: j['bio'] as String?,
      location: j['location'] as String?,
      linkedinUrl: j['linkedinUrl'] as String?,
      website: j['website'] as String?,
      profileCompleted: j['profileCompleted'] as bool? ?? false,
      discoverable: p['discoverable'] as bool? ?? true,
      showOnlineStatus: p['showOnlineStatus'] as bool? ?? true,
      showReadReceipts: p['showReadReceipts'] as bool? ?? true,
      aiProcessingConsent: p['aiProcessingConsent'] as bool? ?? false,
      hasPassword: j['hasPassword'] as bool? ?? true,
      isDemo: j['isDemo'] as bool? ?? false,
    );
  }
}

@immutable
class StartupMetrics {
  const StartupMetrics({
    this.mrr,
    this.arr,
    this.activeCustomers,
    this.customerGrowthPct,
    this.revenueGrowthPct,
    this.monthlyExpenses,
    this.runwayMonths,
    this.retentionPct,
    this.verified = false,
  });
  final double? mrr,
      arr,
      customerGrowthPct,
      revenueGrowthPct,
      monthlyExpenses,
      retentionPct;
  final int? activeCustomers, runwayMonths;
  final bool verified;
  factory StartupMetrics.fromJson(Json j) => StartupMetrics(
    mrr: _d(j['mrr']),
    arr: _d(j['arr']),
    activeCustomers: _i(j['activeCustomers']),
    customerGrowthPct: _d(j['customerGrowthPct']),
    revenueGrowthPct: _d(j['revenueGrowthPct']),
    monthlyExpenses: _d(j['monthlyExpenses']),
    runwayMonths: _i(j['runwayMonths']),
    retentionPct: _d(j['retentionPct']),
    verified: j['verified'] as bool? ?? false,
  );
}

@immutable
class StartupDocument {
  const StartupDocument(
    this.id,
    this.kind,
    this.title,
    this.mimeType,
    this.url,
  );
  final String id, kind, title, mimeType, url;
  factory StartupDocument.fromJson(Json j) => StartupDocument(
    j['id'] as String,
    j['kind'] as String,
    j['title'] as String,
    j['mimeType'] as String,
    j['url'] as String,
  );
}

@immutable
class AssessmentSummary {
  const AssessmentSummary({
    required this.id,
    this.score,
    this.stars,
    required this.status,
    required this.createdAt,
  });
  final String id, status;
  final int? score, stars;
  final DateTime createdAt;
  factory AssessmentSummary.fromJson(Json j) => AssessmentSummary(
    id: j['id'] as String,
    score: _i(j['overallScore']),
    stars: _i(j['stars']),
    status: j['status'] as String,
    createdAt: _dt(j['createdAt'])!,
  );
}

@immutable
class Startup {
  const Startup(this.raw);
  final Json raw;
  String get id => raw['id'] as String;
  String get ownerId => raw['ownerId'] as String;
  String get name => raw['name'] as String;
  String? get logoUrl => raw['logoUrl'] as String?;
  String? get coverUrl => raw['coverUrl'] as String?;
  String? get website => raw['website'] as String?;
  String? get tagline => raw['tagline'] as String?;
  String? get description => raw['description'] as String?;
  DateTime? get foundedAt => _dt(raw['foundedAt']);
  String? get headquarters => raw['headquarters'] as String?;
  int? get teamSize => _i(raw['teamSize']);
  List<Industry> get industries => _ol(raw['industries'], Industry.fromJson);
  String? get problem => raw['problem'] as String?;
  String? get solution => raw['solution'] as String?;
  String? get targetMarket => raw['targetMarket'] as String?;
  String? get targetCustomers => raw['targetCustomers'] as String?;
  String? get usp => raw['usp'] as String?;
  String? get competitors => raw['competitors'] as String?;
  String? get businessModel => raw['businessModel'] as String?;
  String? get revenueModel => raw['revenueModel'] as String?;
  String? get stage => raw['stage'] as String?;
  double? get fundingRequired => _d(raw['fundingRequired']);
  double? get fundingRaised => _d(raw['fundingRaised']);
  String get currency => raw['currency'] as String? ?? 'INR';
  String? get productStatus => raw['productStatus'] as String?;
  String? get demoVideoUrl => raw['demoVideoUrl'] as String?;
  String? get founderIntro => raw['founderIntro'] as String?;
  String get status => raw['status'] as String? ?? 'DRAFT';
  String get verificationStatus =>
      raw['verificationStatus'] as String? ?? 'UNVERIFIED';
  String get financialsVisibility =>
      raw['financialsVisibility'] as String? ?? 'MATCHES_ONLY';
  String get pitchDeckVisibility =>
      raw['pitchDeckVisibility'] as String? ?? 'MATCHES_ONLY';
  StartupMetrics? get metrics => raw['metrics'] == null
      ? null
      : StartupMetrics.fromJson(raw['metrics'] as Json);
  bool get financialsHidden => raw['financialsHidden'] as bool? ?? false;
  bool get pitchDeckHidden => raw['pitchDeckHidden'] as bool? ?? false;
  List<StartupDocument> get documents =>
      _ol(raw['documents'], StartupDocument.fromJson);
  AssessmentSummary? get latestAssessment => raw['latestAssessment'] == null
      ? null
      : AssessmentSummary.fromJson(raw['latestAssessment'] as Json);
  int get completion => _i(raw['completion']) ?? 0;
  int get wizardStep => _i(raw['wizardStep']) ?? 1;
  bool get isDemo => raw['isDemo'] as bool? ?? false;
}

@immutable
class InvestorDetails {
  const InvestorDetails(this.raw);
  final Json raw;
  String? get firmName => raw['firmName'] as String?;
  String? get investorType => raw['investorType'] as String?;
  int? get yearsExperience => _i(raw['yearsExperience']);
  String? get thesis => raw['thesis'] as String?;
  double? get minInvestment => _d(raw['minInvestment']);
  double? get maxInvestment => _d(raw['maxInvestment']);
  String get currency => raw['currency'] as String? ?? 'INR';
  List<String> get preferredStages => _sl(raw['preferredStages']);
  List<String> get preferredGeographies => _sl(raw['preferredGeographies']);
  List<String> get portfolioCompanies => _sl(raw['portfolioCompanies']);
  bool get mentorshipAvailable => raw['mentorshipAvailable'] as bool? ?? false;
  String get verificationStatus =>
      raw['verificationStatus'] as String? ?? 'UNVERIFIED';
  List<Industry> get industries => _ol(raw['industries'], Industry.fromJson);
  int get completion => _i(raw['completion']) ?? 0;
  int get wizardStep => _i(raw['wizardStep']) ?? 1;
}

@immutable
class Profile {
  const Profile(this.raw);
  final Json raw;
  String get id => raw['id'] as String;
  String get fullName => raw['fullName'] as String;
  UserRole? get role => UserRole.parse(raw['role']);
  String? get avatarUrl => raw['avatarUrl'] as String?;
  String? get coverUrl => raw['coverUrl'] as String?;
  String? get headline => raw['headline'] as String?;
  String? get bio => raw['bio'] as String?;
  String? get location => raw['location'] as String?;
  String? get linkedinUrl => raw['linkedinUrl'] as String?;
  String? get website => raw['website'] as String?;
  bool get isDemo => raw['isDemo'] as bool? ?? false;
  bool get verified => raw['verified'] as bool? ?? false;
  DateTime? get lastActiveAt => _dt(raw['lastActiveAt']);
  Json? get founder => raw['founder'] as Json?;
  List<String> get skills => _sl(founder?['skills']);
  String? get education => founder?['education'] as String?;
  String? get experience => founder?['experience'] as String?;
  int get founderCompletion => _i(founder?['completion']) ?? 0;
  InvestorDetails? get investor =>
      raw['investor'] == null ? null : InvestorDetails(raw['investor'] as Json);
  Startup? get startup =>
      raw['startup'] == null ? null : Startup(raw['startup'] as Json);
  String get access => raw['access'] as String? ?? 'PUBLIC';
  bool get shortlisted => raw['shortlisted'] as bool? ?? false;
  bool get following => raw['following'] as bool? ?? false;
  int get followerCount => _i(raw['followerCount']) ?? 0;
  int get completion => role == UserRole.investor
      ? (investor?.completion ?? 0)
      : founderCompletion;
}

@immutable
class Compatibility {
  const Compatibility({
    required this.available,
    this.score,
    this.reasons = const [],
    this.breakdown,
  });
  final bool available;
  final int? score;
  final List<String> reasons;
  final Map<String, double>? breakdown;
  factory Compatibility.fromJson(Json? j) {
    if (j == null) return const Compatibility(available: false);
    return Compatibility(
      available: j['available'] as bool? ?? j['score'] != null,
      score: _i(j['score']),
      reasons: _sl(j['reasons']),
      breakdown: (j['breakdown'] as Map?)?.map(
        (k, v) => MapEntry(k as String, (v as num).toDouble()),
      ),
    );
  }
}

/// A card in the discovery deck: either an investor (shown to founders) or a startup (shown to investors).
@immutable
class DiscoveryCard {
  const DiscoveryCard(this.raw);
  final Json raw;
  bool get isInvestor => raw['kind'] == 'INVESTOR';
  String get userId => raw['userId'] as String;
  String get fullName => raw['fullName'] as String;
  String? get avatarUrl => raw['avatarUrl'] as String?;
  String? get coverUrl => raw['coverUrl'] as String?;
  String? get headline => raw['headline'] as String?;
  String? get bio => raw['bio'] as String?;
  String? get location => raw['location'] as String?;
  bool get isDemo => raw['isDemo'] as bool? ?? false;
  bool get verified => raw['verified'] as bool? ?? false;
  Json get investor => (raw['investor'] as Json?) ?? const {};
  Json get startup => (raw['startup'] as Json?) ?? const {};
  Compatibility get compatibility =>
      Compatibility.fromJson(raw['compatibility'] as Json?);

  String get title =>
      isInvestor ? fullName : (startup['name'] as String? ?? fullName);
  String? get imageUrl => isInvestor
      ? (avatarUrl ?? coverUrl)
      : (startup['coverUrl'] as String? ??
            startup['logoUrl'] as String? ??
            avatarUrl);
  List<String> get industryNames =>
      ((isInvestor ? investor['industries'] : startup['industries']) as List? ??
              const [])
          .map((e) => (e as Json)['name'] as String)
          .toList();
}

@immutable
class MatchUser {
  const MatchUser(this.raw);
  final Json raw;
  String get id => raw['id'] as String;
  String get fullName => raw['fullName'] as String;
  String? get avatarUrl => raw['avatarUrl'] as String?;
  String? get headline => raw['headline'] as String?;
  UserRole? get role => UserRole.parse(raw['role']);
  bool get isDemo => raw['isDemo'] as bool? ?? false;
  bool? get online => raw['online'] as bool?;
  String? get startupName => (raw['startup'] as Json?)?['name'] as String?;
  String? get firmName => raw['firmName'] as String?;
  String get subtitle =>
      firmName ?? startupName ?? headline ?? role?.label ?? '';
}

@immutable
class MatchItem {
  const MatchItem(this.raw);
  final Json raw;
  String get id => raw['id'] as String;
  int? get compatibility => _i(raw['compatibility']);
  List<String> get reasons => _sl(raw['reasons']);
  String? get conversationId => raw['conversationId'] as String?;
  DateTime get createdAt => _dt(raw['createdAt'])!;
  MatchUser get user => MatchUser(raw['user'] as Json);
}

@immutable
class Attachment {
  const Attachment(this.raw);
  final Json raw;
  String get id => raw['id'] as String;
  String get name => raw['name'] as String;
  String get mimeType => raw['mimeType'] as String;
  String get url => raw['url'] as String;
  int get sizeBytes => _i(raw['sizeBytes']) ?? 0;
  bool get isImage => mimeType.startsWith('image/');
}

enum SendState { sending, sent, failed }

@immutable
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.clientId,
    required this.body,
    required this.createdAt,
    this.deliveredAt,
    this.readAt,
    this.attachments = const [],
    this.sendState = SendState.sent,
    this.localAttachmentIds = const [],
  });

  final String id, conversationId, senderId, clientId, body;
  final DateTime createdAt;
  final DateTime? deliveredAt, readAt;
  final List<Attachment> attachments;
  final SendState sendState;
  final List<String> localAttachmentIds;

  factory ChatMessage.fromJson(Json j) => ChatMessage(
    id: j['id'] as String,
    conversationId: j['conversationId'] as String,
    senderId: j['senderId'] as String,
    clientId: j['clientId'] as String,
    body: j['body'] as String? ?? '',
    createdAt: _dt(j['createdAt'])!,
    deliveredAt: _dt(j['deliveredAt']),
    readAt: _dt(j['readAt']),
    attachments: _ol(j['attachments'], Attachment.new),
  );

  ChatMessage copyWith({
    DateTime? deliveredAt,
    DateTime? readAt,
    SendState? sendState,
  }) => ChatMessage(
    id: id,
    conversationId: conversationId,
    senderId: senderId,
    clientId: clientId,
    body: body,
    createdAt: createdAt,
    deliveredAt: deliveredAt ?? this.deliveredAt,
    readAt: readAt ?? this.readAt,
    attachments: attachments,
    sendState: sendState ?? this.sendState,
    localAttachmentIds: localAttachmentIds,
  );
}

@immutable
class ConversationSummary {
  const ConversationSummary(this.raw);
  final Json raw;
  String get id => raw['id'] as String;
  String? get matchId => raw['matchId'] as String?;
  MatchUser get user => MatchUser(raw['user'] as Json);
  ChatMessage? get lastMessage => raw['lastMessage'] == null
      ? null
      : ChatMessage.fromJson(raw['lastMessage'] as Json);
  DateTime get lastMessageAt => _dt(raw['lastMessageAt'])!;
  int get unreadCount => _i(raw['unreadCount']) ?? 0;
}

@immutable
class AppNotification {
  const AppNotification(this.raw);
  final Json raw;
  String get id => raw['id'] as String;
  String get type => raw['type'] as String;
  String get title => raw['title'] as String;
  String get body => raw['body'] as String;
  Json get data => (raw['data'] as Json?) ?? const {};
  bool get read => raw['readAt'] != null;
  DateTime get createdAt => _dt(raw['createdAt'])!;
  String? get route => data['route'] as String?;
}

@immutable
class Post {
  const Post(this.raw);
  final Json raw;
  String get id => raw['id'] as String;
  MatchUser get author => MatchUser(raw['author'] as Json);
  String get category => raw['category'] as String;
  String get body => raw['body'] as String;
  List<String> get mediaUrls => ((raw['media'] as List?) ?? const [])
      .map((m) => (m as Json)['url'] as String)
      .toList();
  Json? get poll => raw['poll'] as Json?;
  int get likeCount => _i(raw['likeCount']) ?? 0;
  int get commentCount => _i(raw['commentCount']) ?? 0;
  bool get likedByMe => raw['likedByMe'] as bool? ?? false;
  bool get bookmarkedByMe => raw['bookmarkedByMe'] as bool? ?? false;
  bool get isMine => raw['isMine'] as bool? ?? false;
  bool get isDemo => raw['isDemo'] as bool? ?? false;
  bool get edited => raw['editedAt'] != null;
  DateTime get createdAt => _dt(raw['createdAt'])!;
  Post copyWith(Json patch) => Post({...raw, ...patch});
}

@immutable
class AssessmentCategory {
  const AssessmentCategory(
    this.key,
    this.label,
    this.score,
    this.maxScore,
    this.rationale,
    this.evidence,
  );
  final String key, label;
  final double score;
  final int maxScore;
  final String? rationale;
  final List<Json> evidence;
  double get ratio => maxScore == 0 ? 0 : score / maxScore;
  factory AssessmentCategory.fromJson(Json j) => AssessmentCategory(
    j['key'] as String,
    j['label'] as String,
    _d(j['score'])!,
    _i(j['maxScore'])!,
    j['rationale'] as String?,
    ((j['evidence'] as List?) ?? const []).cast<Json>(),
  );
}

@immutable
class Assessment {
  const Assessment(this.raw);
  final Json raw;
  String get id => raw['id'] as String;
  String get startupId => raw['startupId'] as String;
  String get startupName => raw['startupName'] as String? ?? '';
  String get status => raw['status'] as String;
  bool get completed => status == 'COMPLETED';
  int? get overallScore => _i(raw['overallScore']);
  int? get stars => _i(raw['stars']);
  String? get label => raw['label'] as String?;
  int get evidenceCompleteness => _i(raw['evidenceCompleteness']) ?? 0;
  String get confidence => raw['confidence'] as String? ?? 'LOW';
  String get rubricVersion => raw['rubricVersion'] as String? ?? '';
  DateTime get createdAt => _dt(raw['createdAt'])!;
  List<AssessmentCategory> get categories =>
      _ol(raw['categories'], AssessmentCategory.fromJson);
  List<String> get strengths => _sl(raw['strengths']);
  List<String> get weaknesses => _sl(raw['weaknesses']);
  List<String> get risks => _sl(raw['risks']);
  List<String> get missingInformation => _sl(raw['missingInformation']);
  List<String> get recommendations => _sl(raw['recommendations']);
  List<String> get suggestedInvestorTypes => _sl(raw['suggestedInvestorTypes']);
  bool get redacted => raw['redacted'] as bool? ?? false;
  String get disclaimer => raw['disclaimer'] as String? ?? '';
}

@immutable
class Meeting {
  const Meeting(this.raw);
  final Json raw;
  String get id => raw['id'] as String;
  String get title => raw['title'] as String;
  String? get agenda => raw['agenda'] as String?;
  DateTime get startsAt => _dt(raw['startsAt'])!;
  int get durationMinutes => _i(raw['durationMinutes'])!;
  String get timezone => raw['timezone'] as String;
  String? get meetingLink => raw['meetingLink'] as String?;
  String get status => raw['status'] as String;
  bool get isOrganizer => raw['isOrganizer'] as bool? ?? false;
  MatchUser get otherUser => MatchUser(raw['otherUser'] as Json);
}
