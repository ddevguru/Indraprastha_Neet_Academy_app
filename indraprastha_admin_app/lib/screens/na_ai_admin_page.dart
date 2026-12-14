import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../services/na_ai_admin_service.dart';

class NaAiAdminPage extends StatefulWidget {
  const NaAiAdminPage({super.key});

  @override
  State<NaAiAdminPage> createState() => _NaAiAdminPageState();
}

class _NaAiAdminPageState extends State<NaAiAdminPage> {
  int _section = 0;
  bool _loading = true;
  String? _error;

  Map<String, dynamic> _overview = {};
  List<Map<String, dynamic>> _subjects = [];
  List<Map<String, dynamic>> _classes = [];
  List<Map<String, dynamic>> _chapters = [];
  List<Map<String, dynamic>> _sources = [];
  List<Map<String, dynamic>> _jobs = [];
  List<Map<String, dynamic>> _logs = [];

  // Upload PDF State
  int? _selSubjectId;
  int? _selClassId;
  int? _selChapterId;
  final _pdfTitleCtrl = TextEditingController();
  final _pdfDescCtrl = TextEditingController();
  final _pdfPagesCtrl = TextEditingController();
  final _pdfTagsCtrl = TextEditingController(text: 'biology, ncert');
  File? _pickedPdf;
  bool _uploadingPdf = false;

  // YouTube State
  final _ytUrlCtrl = TextEditingController();
  final _ytTitleCtrl = TextEditingController();
  final _ytDescCtrl = TextEditingController();
  bool _uploadingYt = false;

  // Curriculum Create State
  final _newClassCtrl = TextEditingController();
  final _newChapNumCtrl = TextEditingController(text: '1');
  final _newChapNameCtrl = TextEditingController();

  // Playground State
  final _testQuestionCtrl = TextEditingController();
  String _testMode = 'doubt';
  bool _testIncludeUnpub = true;
  bool _testingAi = false;
  Map<String, dynamic>? _testResult;

  @override
  void initState() {
    super.initState();
    _refreshAll();
  }

  @override
  void dispose() {
    _pdfTitleCtrl.dispose();
    _pdfDescCtrl.dispose();
    _pdfPagesCtrl.dispose();
    _pdfTagsCtrl.dispose();
    _ytUrlCtrl.dispose();
    _ytTitleCtrl.dispose();
    _ytDescCtrl.dispose();
    _newClassCtrl.dispose();
    _newChapNumCtrl.dispose();
    _newChapNameCtrl.dispose();
    _testQuestionCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Future.wait([
        NaAiAdminService.getOverview(),
        NaAiAdminService.getSubjects(),
        NaAiAdminService.getClasses(),
        NaAiAdminService.getChapters(),
        NaAiAdminService.getSources(),
        NaAiAdminService.getJobs(),
        NaAiAdminService.getTrainingLogs(),
      ]);
      if (!mounted) return;
      final subjs = res[1] as List<Map<String, dynamic>>;
      final cls = res[2] as List<Map<String, dynamic>>;
      final chaps = res[3] as List<Map<String, dynamic>>;
      setState(() {
        _overview = res[0] as Map<String, dynamic>;
        _subjects = subjs;
        _classes = cls;
        _chapters = chaps;
        _sources = res[4] as List<Map<String, dynamic>>;
        _jobs = res[5] as List<Map<String, dynamic>>;
        _logs = res[6] as List<Map<String, dynamic>>;
        _selSubjectId ??= subjs.isNotEmpty ? subjs.first['id'] as int : null;
        _selClassId ??= cls.isNotEmpty ? cls.first['id'] as int : null;
        _selChapterId ??= chaps.isNotEmpty ? chaps.first['id'] as int : null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const sections = [
      ('Overview', Icons.dashboard_outlined),
      ('Curriculum', Icons.account_tree_outlined),
      ('PDF Upload', Icons.picture_as_pdf_outlined),
      ('YouTube', Icons.smart_display_outlined),
      ('Library', Icons.library_books_outlined),
      ('Jobs & Logs', Icons.history_rounded),
      ('AI Playground', Icons.science_outlined),
    ];

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.psychology_alt_rounded, color: Color(0xFFFF5A00), size: 28),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'NA AI Studio — Knowledge & Tutor Admin',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      'Upload PDFs & YouTube lectures, publish NCERT knowledge, and test grounded whiteboard lessons.',
                      style: TextStyle(fontSize: 12.5, color: Colors.grey),
                    ),
                  ],
                ),
              ),
              IconButton.outlined(
                onPressed: _refreshAll,
                icon: const Icon(Icons.refresh_rounded),
                tooltip: 'Refresh NA AI Data',
              ),
            ],
          ),
          const SizedBox(height: 12),

          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: sections.asMap().entries.map((e) {
                final selected = _section == e.key;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    avatar: Icon(e.value.$2, size: 16),
                    label: Text(e.value.$1),
                    selected: selected,
                    selectedColor: const Color(0xFFFF5A00).withValues(alpha: 0.2),
                    onSelected: (_) => setState(() => _section = e.key),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),

          if (_error != null)
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),

          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : SingleChildScrollView(
                    child: _buildSectionBody(),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionBody() {
    switch (_section) {
      case 0:
        return _buildOverview();
      case 1:
        return _buildCurriculum();
      case 2:
        return _buildPdfUpload();
      case 3:
        return _buildYoutubeUpload();
      case 4:
        return _buildLibrary();
      case 5:
        return _buildJobsAndLogs();
      case 6:
        return _buildPlayground();
      default:
        return _buildOverview();
    }
  }

  Widget _buildOverview() {
    final cards = [
      ('Total Sources', '${_overview['total_sources'] ?? 0}', Icons.library_books, Colors.indigo),
      ('Published Sources', '${_overview['published_sources'] ?? 0}', Icons.check_circle, Colors.green),
      ('Active Chunks', '${_overview['active_chunks'] ?? 0}', Icons.data_object, const Color(0xFFFF5A00)),
      ('Enabled Subjects', '${_overview['enabled_subjects'] ?? 0}', Icons.menu_book, Colors.teal),
      ('Failed Jobs', '${_overview['failed_jobs'] ?? 0}', Icons.error_outline, Colors.red),
    ];

    return Wrap(
      spacing: 14,
      runSpacing: 14,
      children: cards.map((c) {
        return SizedBox(
          width: 220,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(c.$3, color: c.$4, size: 28),
                  const SizedBox(height: 10),
                  Text(c.$2, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                  Text(c.$1, style: const TextStyle(color: Colors.grey, fontSize: 13)),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildCurriculum() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Subjects', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ..._subjects.map((s) {
          final enabled = s['is_enabled'] == true;
          return Card(
            child: SwitchListTile(
              title: Text(s['name']?.toString() ?? ''),
              subtitle: Text(s['description']?.toString() ?? ''),
              value: enabled,
              onChanged: (v) async {
                await NaAiAdminService.toggleSubject(s['id'] as int, v);
                _refreshAll();
              },
            ),
          );
        }),
        const SizedBox(height: 16),
        const Text('Add Class / Chapter', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        _buildScopeSelectors(),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _newClassCtrl,
                decoration: const InputDecoration(labelText: 'New Class Name (e.g. Dropper Batch)'),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(110, 46)),
              onPressed: () async {
                if (_selSubjectId == null || _newClassCtrl.text.trim().isEmpty) return;
                await NaAiAdminService.createClass(_selSubjectId!, _newClassCtrl.text.trim());
                _newClassCtrl.clear();
                _snack('Class added');
                _refreshAll();
              },
              child: const Text('Add Class'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            SizedBox(
              width: 90,
              child: TextField(
                controller: _newChapNumCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Ch #'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _newChapNameCtrl,
                decoration: const InputDecoration(labelText: 'New Chapter Name'),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(120, 46)),
              onPressed: () async {
                if (_selSubjectId == null || _selClassId == null || _newChapNameCtrl.text.trim().isEmpty) return;
                await NaAiAdminService.createChapter(
                  subjectId: _selSubjectId!,
                  classId: _selClassId!,
                  chapterNumber: int.tryParse(_newChapNumCtrl.text) ?? 1,
                  name: _newChapNameCtrl.text.trim(),
                );
                _newChapNameCtrl.clear();
                _snack('Chapter added');
                _refreshAll();
              },
              child: const Text('Add Chapter'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildScopeSelectors() {
    final filteredClasses = _classes.where((c) => c['subject_id'] == _selSubjectId).toList();
    final filteredChapters = _chapters
        .where((ch) => ch['subject_id'] == _selSubjectId && ch['class_id'] == _selClassId)
        .toList();

    return Wrap(
      spacing: 12,
      runSpacing: 10,
      children: [
        DropdownButton<int>(
          value: _subjects.any((s) => s['id'] == _selSubjectId) ? _selSubjectId : null,
          hint: const Text('Subject'),
          items: _subjects
              .map((s) => DropdownMenuItem<int>(value: s['id'] as int, child: Text(s['name'].toString())))
              .toList(),
          onChanged: (v) => setState(() {
            _selSubjectId = v;
            final cls = _classes.where((c) => c['subject_id'] == v).toList();
            _selClassId = cls.isNotEmpty ? cls.first['id'] as int : null;
            final chs = _chapters.where((ch) => ch['subject_id'] == v && ch['class_id'] == _selClassId).toList();
            _selChapterId = chs.isNotEmpty ? chs.first['id'] as int : null;
          }),
        ),
        DropdownButton<int>(
          value: filteredClasses.any((c) => c['id'] == _selClassId) ? _selClassId : null,
          hint: const Text('Class'),
          items: filteredClasses
              .map((c) => DropdownMenuItem<int>(value: c['id'] as int, child: Text(c['name'].toString())))
              .toList(),
          onChanged: (v) => setState(() {
            _selClassId = v;
            final chs = _chapters.where((ch) => ch['subject_id'] == _selSubjectId && ch['class_id'] == v).toList();
            _selChapterId = chs.isNotEmpty ? chs.first['id'] as int : null;
          }),
        ),
        DropdownButton<int>(
          value: filteredChapters.any((ch) => ch['id'] == _selChapterId) ? _selChapterId : null,
          hint: const Text('Chapter'),
          items: filteredChapters
              .map((ch) => DropdownMenuItem<int>(
                    value: ch['id'] as int,
                    child: Text('Ch ${ch['chapter_number']}: ${ch['name']}'),
                  ))
              .toList(),
          onChanged: (v) => setState(() => _selChapterId = v),
        ),
      ],
    );
  }

  Widget _buildPdfUpload() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Upload PDF Knowledge Source', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            _buildScopeSelectors(),
            const SizedBox(height: 12),
            TextField(
              controller: _pdfTitleCtrl,
              decoration: const InputDecoration(labelText: 'Source Title *'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _pdfDescCtrl,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _pdfPagesCtrl,
                    decoration: const InputDecoration(labelText: 'Page Range (optional, e.g. 1-18)'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _pdfTagsCtrl,
                    decoration: const InputDecoration(labelText: 'Tags (comma separated)'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final res = await FilePicker.platform.pickFiles(
                      type: FileType.custom,
                      allowedExtensions: ['pdf'],
                    );
                    if (res != null && res.files.single.path != null) {
                      setState(() {
                        _pickedPdf = File(res.files.single.path!);
                        if (_pdfTitleCtrl.text.trim().isEmpty) {
                          _pdfTitleCtrl.text = res.files.single.name.replaceAll('.pdf', '');
                        }
                      });
                    }
                  },
                  icon: const Icon(Icons.upload_file),
                  label: Text(_pickedPdf == null ? 'Select PDF File' : _pickedPdf!.path.split(Platform.pathSeparator).last),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(180, 44),
                    backgroundColor: const Color(0xFFFF5A00),
                  ),
                  onPressed: _uploadingPdf
                      ? null
                      : () async {
                          if (_pickedPdf == null || _selSubjectId == null || _selClassId == null || _selChapterId == null) {
                            _snack('Select Subject, Class, Chapter, and PDF file', isError: true);
                            return;
                          }
                          setState(() => _uploadingPdf = true);
                          try {
                            await NaAiAdminService.uploadPdfSource(
                              file: _pickedPdf!,
                              subjectId: _selSubjectId!,
                              classId: _selClassId!,
                              chapterId: _selChapterId!,
                              title: _pdfTitleCtrl.text.trim().isNotEmpty ? _pdfTitleCtrl.text.trim() : 'PDF Source',
                              description: _pdfDescCtrl.text.trim(),
                              pageRange: _pdfPagesCtrl.text.trim(),
                              tags: _pdfTagsCtrl.text.trim(),
                            );
                            _pdfTitleCtrl.clear();
                            _pdfDescCtrl.clear();
                            setState(() {
                              _pickedPdf = null;
                              _uploadingPdf = false;
                            });
                            _snack('PDF ingested & indexed! Publish it in Library tab.');
                            _refreshAll();
                          } catch (e) {
                            setState(() => _uploadingPdf = false);
                            _snack('$e', isError: true);
                          }
                        },
                  icon: const Icon(Icons.cloud_upload_rounded),
                  label: Text(_uploadingPdf ? 'Processing...' : 'Upload & Train'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildYoutubeUpload() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Ingest YouTube Lecture', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            _buildScopeSelectors(),
            const SizedBox(height: 12),
            TextField(
              controller: _ytUrlCtrl,
              decoration: const InputDecoration(labelText: 'YouTube Video / Live URL *'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _ytTitleCtrl,
              decoration: const InputDecoration(labelText: 'Lecture Title *'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _ytDescCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Summary / Topics Covered'),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size(180, 44),
                backgroundColor: const Color(0xFFFF5A00),
              ),
              onPressed: _uploadingYt
                  ? null
                  : () async {
                      if (_ytUrlCtrl.text.trim().isEmpty || _selSubjectId == null || _selClassId == null || _selChapterId == null) {
                        _snack('Select Subject, Class, Chapter and enter YouTube URL', isError: true);
                        return;
                      }
                      setState(() => _uploadingYt = true);
                      try {
                        await NaAiAdminService.uploadYoutubeSource(
                          subjectId: _selSubjectId!,
                          classId: _selClassId!,
                          chapterId: _selChapterId!,
                          youtubeUrl: _ytUrlCtrl.text.trim(),
                          title: _ytTitleCtrl.text.trim().isNotEmpty ? _ytTitleCtrl.text.trim() : 'YouTube Lecture',
                          description: _ytDescCtrl.text.trim(),
                        );
                        _ytUrlCtrl.clear();
                        _ytTitleCtrl.clear();
                        _ytDescCtrl.clear();
                        setState(() => _uploadingYt = false);
                        _snack('YouTube lecture indexed!');
                        _refreshAll();
                      } catch (e) {
                        setState(() => _uploadingYt = false);
                        _snack('$e', isError: true);
                      }
                    },
              icon: const Icon(Icons.video_library_rounded),
              label: Text(_uploadingYt ? 'Ingesting...' : 'Ingest YouTube'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLibrary() {
    return Column(
      children: _sources.map((s) {
        final id = s['id'] as int;
        final isPub = s['is_published'] == true;
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          child: ListTile(
            leading: Icon(
              s['source_type'] == 'youtube' ? Icons.smart_display : Icons.picture_as_pdf,
              color: isPub ? Colors.green : Colors.amber,
            ),
            title: Text(s['title']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              '${s['subject_name'] ?? ''} • ${s['class_name'] ?? ''} • ${s['chapter_name'] ?? ''} | Chunks: ${s['chunk_count'] ?? 0} | Status: ${s['processing_status'] ?? ''}',
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(100, 36),
                    backgroundColor: isPub ? Colors.orange : Colors.green,
                  ),
                  onPressed: () async {
                    await NaAiAdminService.setSourcePublished(id, !isPub);
                    _refreshAll();
                  },
                  child: Text(isPub ? 'Unpublish' : 'Publish'),
                ),
                const SizedBox(width: 6),
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: () async {
                    await NaAiAdminService.deleteSource(id);
                    _refreshAll();
                  },
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildJobsAndLogs() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Processing Jobs', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ..._jobs.take(20).map((j) => Card(
              child: ListTile(
                title: Text('${j['source_title'] ?? 'Source'} (${j['job_type']})'),
                subtitle: Text('Status: ${j['status']} • Progress: ${j['progress_percent']}%'),
              ),
            )),
        const SizedBox(height: 16),
        const Text('Training Logs', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ..._logs.take(30).map((l) => ListTile(
              dense: true,
              leading: Icon(
                l['level'] == 'ERROR' ? Icons.error : Icons.info_outline,
                color: l['level'] == 'ERROR' ? Colors.red : Colors.blue,
                size: 18,
              ),
              title: Text(l['message']?.toString() ?? ''),
              subtitle: Text('${l['source_title'] ?? ''} • ${l['stage'] ?? ''}'),
            )),
      ],
    );
  }

  Widget _buildPlayground() {
    final lesson = _testResult?['lesson'] as Map<String, dynamic>?;
    final sources = _testResult?['retrieved_sources'] as List? ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('AI Testing Playground', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                _buildScopeSelectors(),
                const SizedBox(height: 10),
                Row(
                  children: [
                    DropdownButton<String>(
                      value: _testMode,
                      items: const [
                        DropdownMenuItem(value: 'learn', child: Text('Learn Mode')),
                        DropdownMenuItem(value: 'doubt', child: Text('Doubt Mode')),
                        DropdownMenuItem(value: 'revision', child: Text('Revision Mode')),
                      ],
                      onChanged: (v) => setState(() => _testMode = v ?? 'doubt'),
                    ),
                    const SizedBox(width: 16),
                    Checkbox(
                      value: _testIncludeUnpub,
                      onChanged: (v) => setState(() => _testIncludeUnpub = v ?? true),
                    ),
                    const Text('Include Unpublished'),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _testQuestionCtrl,
                  decoration: const InputDecoration(labelText: 'Test Student Question *'),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(160, 44),
                    backgroundColor: const Color(0xFFFF5A00),
                  ),
                  onPressed: _testingAi
                      ? null
                      : () async {
                          if (_testQuestionCtrl.text.trim().isEmpty || _selSubjectId == null) return;
                          setState(() => _testingAi = true);
                          try {
                            final r = await NaAiAdminService.testAi(
                              question: _testQuestionCtrl.text.trim(),
                              subjectId: _selSubjectId!,
                              classId: _selClassId,
                              chapterId: _selChapterId,
                              mode: _testMode,
                              includeUnpublished: _testIncludeUnpub,
                            );
                            setState(() {
                              _testResult = r;
                              _testingAi = false;
                            });
                          } catch (e) {
                            setState(() => _testingAi = false);
                            _snack('$e', isError: true);
                          }
                        },
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(_testingAi ? 'Testing...' : 'Run Grounded Test'),
                ),
              ],
            ),
          ),
        ),
        if (lesson != null) ...[
          const SizedBox(height: 14),
          Card(
            color: const Color(0xFF0F172A),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Whiteboard Output: ${lesson['lesson_title']}',
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  ...(lesson['blocks'] as List? ?? []).map((b) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          '[${b['type']}] ${b['title'] ?? ''}: ${b['content'] ?? (b['items'] as List? ?? []).join('; ')}',
                          style: const TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      )),
                ],
              ),
            ),
          ),
        ],
        if (sources.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('Retrieved Grounded Chunks:', style: TextStyle(fontWeight: FontWeight.bold)),
          ...sources.map((s) => Card(
                child: ListTile(
                  title: Text('${s['citation_label']} (Score: ${s['combined_score']})'),
                  subtitle: Text(s['excerpt']?.toString() ?? ''),
                ),
              )),
        ],
      ],
    );
  }
}

