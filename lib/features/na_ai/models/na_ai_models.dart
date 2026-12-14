class NaAiSubject {
  final int id;
  final String name;
  final String slug;
  final String description;
  final bool isEnabled;

  NaAiSubject({
    required this.id,
    required this.name,
    required this.slug,
    this.description = '',
    this.isEnabled = true,
  });

  factory NaAiSubject.fromJson(Map<String, dynamic> json) {
    return NaAiSubject(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      name: json['name']?.toString() ?? '',
      slug: json['slug']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      isEnabled: json['is_enabled'] != false,
    );
  }
}

class NaAiClass {
  final int id;
  final int subjectId;
  final String name;
  final bool isEnabled;

  NaAiClass({
    required this.id,
    required this.subjectId,
    required this.name,
    this.isEnabled = true,
  });

  factory NaAiClass.fromJson(Map<String, dynamic> json) {
    return NaAiClass(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      subjectId: int.tryParse(json['subject_id']?.toString() ?? '0') ?? 0,
      name: json['name']?.toString() ?? '',
      isEnabled: json['is_enabled'] != false,
    );
  }
}

class NaAiChapter {
  final int id;
  final int subjectId;
  final int classId;
  final int chapterNumber;
  final String name;
  final String description;

  NaAiChapter({
    required this.id,
    required this.subjectId,
    required this.classId,
    required this.chapterNumber,
    required this.name,
    this.description = '',
  });

  factory NaAiChapter.fromJson(Map<String, dynamic> json) {
    return NaAiChapter(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      subjectId: int.tryParse(json['subject_id']?.toString() ?? '0') ?? 0,
      classId: int.tryParse(json['class_id']?.toString() ?? '0') ?? 0,
      chapterNumber: int.tryParse(json['chapter_number']?.toString() ?? '1') ?? 1,
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
    );
  }
}

class NaAiSourceRef {
  final int sourceId;
  final String sourceTitle;
  final String sourceType;
  final int? pageNumber;
  final int? timestampStart;
  final String citationLabel;

  NaAiSourceRef({
    required this.sourceId,
    required this.sourceTitle,
    required this.sourceType,
    this.pageNumber,
    this.timestampStart,
    required this.citationLabel,
  });

  factory NaAiSourceRef.fromJson(Map<String, dynamic> json) {
    return NaAiSourceRef(
      sourceId: int.tryParse(json['source_id']?.toString() ?? '0') ?? 0,
      sourceTitle: json['source_title']?.toString() ?? '',
      sourceType: json['source_type']?.toString() ?? 'pdf',
      pageNumber: int.tryParse(json['page_number']?.toString() ?? ''),
      timestampStart: int.tryParse(json['timestamp_start']?.toString() ?? ''),
      citationLabel: json['citation_label']?.toString() ?? '',
    );
  }
}

class NaAiWhiteboardBlock {
  final String id;
  final String type;
  final String? title;
  final String? content;
  final List<String> items;
  final List<String> tableHeaders;
  final List<List<String>> tableRows;
  final String? diagramId;
  final String? diagramCaption;
  final String narration;
  final int durationEstimate;
  final List<NaAiSourceRef> sourceRefs;

  NaAiWhiteboardBlock({
    required this.id,
    required this.type,
    this.title,
    this.content,
    this.items = const [],
    this.tableHeaders = const [],
    this.tableRows = const [],
    this.diagramId,
    this.diagramCaption,
    this.narration = '',
    this.durationEstimate = 5,
    this.sourceRefs = const [],
  });

  factory NaAiWhiteboardBlock.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List? ?? [];
    final rawHeaders = json['table_headers'] as List? ?? [];
    final rawRows = json['table_rows'] as List? ?? [];
    final rawRefs = json['source_refs'] as List? ?? [];

    return NaAiWhiteboardBlock(
      id: json['id']?.toString() ?? '',
      type: json['type']?.toString() ?? 'paragraph',
      title: json['title']?.toString(),
      content: json['content']?.toString(),
      items: rawItems.map((e) => e.toString()).toList(),
      tableHeaders: rawHeaders.map((e) => e.toString()).toList(),
      tableRows: rawRows
          .whereType<List>()
          .map((r) => r.map((c) => c.toString()).toList())
          .toList(),
      diagramId: json['diagram_id']?.toString(),
      diagramCaption: json['diagram_caption']?.toString(),
      narration: json['narration']?.toString() ?? '',
      durationEstimate: int.tryParse(json['duration_estimate']?.toString() ?? '5') ?? 5,
      sourceRefs: rawRefs
          .whereType<Map>()
          .map((e) => NaAiSourceRef.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class NaAiStructuredLesson {
  final String schemaVersion;
  final String lessonTitle;
  final String subject;
  final String chapter;
  final String mode;
  final String language;
  final bool isGrounded;
  final bool missingInfo;
  final List<NaAiWhiteboardBlock> blocks;

  NaAiStructuredLesson({
    this.schemaVersion = '2.0',
    required this.lessonTitle,
    required this.subject,
    required this.chapter,
    required this.mode,
    this.language = 'English',
    this.isGrounded = true,
    this.missingInfo = false,
    this.blocks = const [],
  });

  factory NaAiStructuredLesson.fromJson(Map<String, dynamic> json) {
    final rawBlocks = json['blocks'] as List? ?? [];
    return NaAiStructuredLesson(
      schemaVersion: json['schema_version']?.toString() ?? '2.0',
      lessonTitle: json['lesson_title']?.toString() ?? '',
      subject: json['subject']?.toString() ?? 'Biology',
      chapter: json['chapter']?.toString() ?? '',
      mode: json['mode']?.toString() ?? 'learn',
      language: json['language']?.toString() ?? 'English',
      isGrounded: json['is_grounded'] == true,
      missingInfo: json['missing_info'] == true,
      blocks: rawBlocks
          .whereType<Map>()
          .map((b) => NaAiWhiteboardBlock.fromJson(Map<String, dynamic>.from(b)))
          .toList(),
    );
  }
}

class NaAiConversationSummary {
  final int id;
  final String title;
  final String mode;
  final int subjectId;
  final int? classId;
  final int? chapterId;
  final String updatedAt;

  NaAiConversationSummary({
    required this.id,
    required this.title,
    required this.mode,
    required this.subjectId,
    this.classId,
    this.chapterId,
    this.updatedAt = '',
  });

  factory NaAiConversationSummary.fromJson(Map<String, dynamic> json) {
    return NaAiConversationSummary(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      title: json['title']?.toString() ?? 'Lesson',
      mode: json['mode']?.toString() ?? 'learn',
      subjectId: int.tryParse(json['subject_id']?.toString() ?? '1') ?? 1,
      classId: int.tryParse(json['class_id']?.toString() ?? ''),
      chapterId: int.tryParse(json['chapter_id']?.toString() ?? ''),
      updatedAt: json['updated_at']?.toString() ?? '',
    );
  }
}

class NaAiConversationMessage {
  final int id;
  final String role;
  final String content;
  final String? mode;
  final NaAiStructuredLesson? lesson;
  final String createdAt;

  NaAiConversationMessage({
    required this.id,
    required this.role,
    required this.content,
    this.mode,
    this.lesson,
    this.createdAt = '',
  });

  factory NaAiConversationMessage.fromJson(Map<String, dynamic> json) {
    NaAiStructuredLesson? parsedLesson;
    if (json['lesson'] is Map) {
      parsedLesson = NaAiStructuredLesson.fromJson(
        Map<String, dynamic>.from(json['lesson'] as Map),
      );
    }
    return NaAiConversationMessage(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      role: json['role']?.toString() ?? 'assistant',
      content: json['content']?.toString() ?? '',
      mode: json['mode']?.toString(),
      lesson: parsedLesson,
      createdAt: json['created_at']?.toString() ?? '',
    );
  }
}

