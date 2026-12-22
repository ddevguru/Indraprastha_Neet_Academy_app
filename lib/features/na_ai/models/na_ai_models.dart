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
  final NaAiSlideDeck? slideDeck;
  final String createdAt;

  NaAiConversationMessage({
    required this.id,
    required this.role,
    required this.content,
    this.mode,
    this.lesson,
    this.slideDeck,
    this.createdAt = '',
  });

  factory NaAiConversationMessage.fromJson(Map<String, dynamic> json) {
    NaAiStructuredLesson? parsedLesson;
    NaAiSlideDeck? parsedDeck;
    if (json['lesson'] is Map) {
      final map = Map<String, dynamic>.from(json['lesson'] as Map);
      if (map['slides'] is List) {
        parsedDeck = NaAiSlideDeck.fromJson(map);
      } else {
        parsedLesson = NaAiStructuredLesson.fromJson(map);
      }
    }
    return NaAiConversationMessage(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      role: json['role']?.toString() ?? 'assistant',
      content: json['content']?.toString() ?? '',
      mode: json['mode']?.toString(),
      lesson: parsedLesson,
      slideDeck: parsedDeck,
      createdAt: json['created_at']?.toString() ?? '',
    );
  }
}

// ==================== JEET AI INTERACTIVE SLIDE MODELS ====================

class NaAiSlidePoint {
  final String text;
  final String tag;

  NaAiSlidePoint({required this.text, this.tag = ''});

  factory NaAiSlidePoint.fromJson(Map<String, dynamic> json) {
    return NaAiSlidePoint(
      text: json['text']?.toString() ?? '',
      tag: json['tag']?.toString() ?? '',
    );
  }
}

class NaAiSlideAnnotation {
  final double atProgress;
  final String type; // underline | circle | arrow | checkmark | note
  final String target; // hook | diagram | diagram_center | point_0 | point_1 | point_2 | point_0_right | point_1_left | point_1_right | point_2_below | hook_below | equation
  final String color; // red | blue | green | orange
  final String text;

  NaAiSlideAnnotation({
    required this.atProgress,
    required this.type,
    required this.target,
    this.color = 'red',
    this.text = '',
  });

  factory NaAiSlideAnnotation.fromJson(Map<String, dynamic> json) {
    return NaAiSlideAnnotation(
      atProgress: (double.tryParse(json['at_progress']?.toString() ?? '0.35') ?? 0.35).clamp(0.05, 0.95),
      type: json['type']?.toString() ?? 'underline',
      target: json['target']?.toString() ?? 'point_0',
      color: json['color']?.toString() ?? 'red',
      text: json['text']?.toString() ?? '',
    );
  }
}

class NaAiSlideCheckIn {
  final bool enabled;
  final String prompt;

  NaAiSlideCheckIn({this.enabled = false, this.prompt = 'Did you understand this clearly?'});

  factory NaAiSlideCheckIn.fromJson(Map<String, dynamic> json) {
    return NaAiSlideCheckIn(
      enabled: json['enabled'] == true,
      prompt: json['prompt']?.toString() ?? 'Did you understand this clearly?',
    );
  }
}

class NaAiSlide {
  final int slideNumber;
  final int totalSlides;
  final String layout;
  final String breadcrumb;
  final String title;
  final String hookQuestion;
  final List<NaAiSlidePoint> points;
  final String equation;
  final Map<String, dynamic>? diagram;
  final List<NaAiSlideAnnotation> annotations;
  final String narration;
  final NaAiSlideCheckIn checkIn;

  NaAiSlide({
    required this.slideNumber,
    required this.totalSlides,
    required this.layout,
    required this.breadcrumb,
    required this.title,
    this.hookQuestion = '',
    this.points = const [],
    this.equation = '',
    this.diagram,
    this.annotations = const [],
    this.narration = '',
    NaAiSlideCheckIn? checkIn,
  }) : checkIn = checkIn ?? NaAiSlideCheckIn();

  factory NaAiSlide.fromJson(Map<String, dynamic> json) {
    final rawPts = json['points'] as List? ?? [];
    final rawAnns = json['annotations'] as List? ?? [];
    return NaAiSlide(
      slideNumber: int.tryParse(json['slide_number']?.toString() ?? '1') ?? 1,
      totalSlides: int.tryParse(json['total_slides']?.toString() ?? '1') ?? 1,
      layout: json['layout']?.toString() ?? 'concept_diagram',
      breadcrumb: json['breadcrumb']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      hookQuestion: json['hook_question']?.toString() ?? '',
      points: rawPts
          .map((e) => e is Map
              ? NaAiSlidePoint.fromJson(Map<String, dynamic>.from(e))
              : NaAiSlidePoint(text: e.toString()))
          .toList(),
      equation: json['equation']?.toString() ?? '',
      diagram: json['diagram'] is Map ? Map<String, dynamic>.from(json['diagram'] as Map) : null,
      annotations: rawAnns
          .whereType<Map>()
          .map((e) => NaAiSlideAnnotation.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      narration: json['narration']?.toString() ?? '',
      checkIn: json['check_in'] is Map
          ? NaAiSlideCheckIn.fromJson(Map<String, dynamic>.from(json['check_in'] as Map))
          : NaAiSlideCheckIn(),
    );
  }
}

class NaAiSlideDeck {
  final String schemaVersion;
  final String sessionTitle;
  final String subject;
  final String chapter;
  final String mode;
  final String studentName;
  final List<NaAiSlide> slides;

  NaAiSlideDeck({
    this.schemaVersion = '3.0',
    required this.sessionTitle,
    required this.subject,
    this.chapter = '',
    this.mode = 'session',
    this.studentName = 'Student',
    this.slides = const [],
  });

  factory NaAiSlideDeck.fromJson(Map<String, dynamic> json) {
    final rawSlides = json['slides'] as List? ?? [];
    return NaAiSlideDeck(
      schemaVersion: json['schema_version']?.toString() ?? '3.0',
      sessionTitle: json['session_title']?.toString() ?? 'AI Lesson',
      subject: json['subject']?.toString() ?? 'NEET',
      chapter: json['chapter']?.toString() ?? '',
      mode: json['mode']?.toString() ?? 'session',
      studentName: json['student_name']?.toString() ?? 'Student',
      slides: rawSlides
          .whereType<Map>()
          .map((e) => NaAiSlide.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class NaAiSessionItem {
  final String id;
  final String title;
  final int durationMin;
  final String tag;
  final String subject;
  final String subjectSlug;
  final String chapter;
  final String courseId;
  final int lastSlide;
  final int totalSlides;
  final bool completed;

  NaAiSessionItem({
    required this.id,
    required this.title,
    this.durationMin = 40,
    this.tag = 'NEET',
    this.subject = 'Physics',
    this.subjectSlug = 'physics',
    this.chapter = '',
    this.courseId = '',
    this.lastSlide = 0,
    this.totalSlides = 0,
    this.completed = false,
  });

  factory NaAiSessionItem.fromJson(Map<String, dynamic> json) {
    return NaAiSessionItem(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      durationMin: int.tryParse(json['duration_min']?.toString() ?? '40') ?? 40,
      tag: json['tag']?.toString() ?? 'NEET',
      subject: json['subject']?.toString() ?? 'Physics',
      subjectSlug: json['subject_slug']?.toString() ?? 'physics',
      chapter: json['chapter']?.toString() ?? '',
      courseId: json['course_id']?.toString() ?? '',
      lastSlide: int.tryParse(json['last_slide']?.toString() ?? '0') ?? 0,
      totalSlides: int.tryParse(json['total_slides']?.toString() ?? '0') ?? 0,
      completed: json['completed'] == true,
    );
  }
}

class NaAiCourseChapter {
  final String id;
  final String name;
  final int practicePapers;
  final List<NaAiSessionItem> sessions;

  NaAiCourseChapter({
    required this.id,
    required this.name,
    this.practicePapers = 2,
    this.sessions = const [],
  });

  factory NaAiCourseChapter.fromJson(Map<String, dynamic> json) {
    final rawSessions = json['sessions'] as List? ?? [];
    return NaAiCourseChapter(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      practicePapers: int.tryParse(json['practice_papers']?.toString() ?? '2') ?? 2,
      sessions: rawSessions
          .whereType<Map>()
          .map((e) => NaAiSessionItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class NaAiCourseSubject {
  final String slug;
  final String name;
  final int practicePapers;
  final int testsCount;
  final int totalSessions;
  final List<NaAiCourseChapter> chapters;

  NaAiCourseSubject({
    required this.slug,
    required this.name,
    this.practicePapers = 0,
    this.testsCount = 0,
    this.totalSessions = 0,
    this.chapters = const [],
  });

  factory NaAiCourseSubject.fromJson(Map<String, dynamic> json) {
    final rawCh = json['chapters'] as List? ?? [];
    return NaAiCourseSubject(
      slug: json['slug']?.toString() ?? 'physics',
      name: json['name']?.toString() ?? 'Physics',
      practicePapers: int.tryParse(json['practice_papers']?.toString() ?? '0') ?? 0,
      testsCount: int.tryParse(json['tests_count']?.toString() ?? '0') ?? 0,
      totalSessions: int.tryParse(json['total_sessions']?.toString() ?? '0') ?? 0,
      chapters: rawCh
          .whereType<Map>()
          .map((e) => NaAiCourseChapter.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class NaAiCourse {
  final String id;
  final String title;
  final String subtitle;
  final String durationLabel;
  final int practicePapers;
  final int testsCount;
  final int totalSessions;
  final int completedSessions;
  final int progressPercent;
  final List<NaAiCourseSubject> subjects;

  NaAiCourse({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.durationLabel,
    this.practicePapers = 0,
    this.testsCount = 0,
    this.totalSessions = 0,
    this.completedSessions = 0,
    this.progressPercent = 0,
    this.subjects = const [],
  });

  factory NaAiCourse.fromJson(Map<String, dynamic> json) {
    final rawSubj = json['subjects'] as List? ?? [];
    return NaAiCourse(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      subtitle: json['subtitle']?.toString() ?? '',
      durationLabel: json['duration_label']?.toString() ?? '',
      practicePapers: int.tryParse(json['practice_papers']?.toString() ?? '0') ?? 0,
      testsCount: int.tryParse(json['tests_count']?.toString() ?? '0') ?? 0,
      totalSessions: int.tryParse(json['total_sessions']?.toString() ?? '0') ?? 0,
      completedSessions: int.tryParse(json['completed_sessions']?.toString() ?? '0') ?? 0,
      progressPercent: int.tryParse(json['progress_percent']?.toString() ?? '0') ?? 0,
      subjects: rawSubj
          .whereType<Map>()
          .map((e) => NaAiCourseSubject.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

