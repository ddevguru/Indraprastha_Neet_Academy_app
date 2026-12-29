const express = require('express');
const router = express.Router();
const jwt = require('jsonwebtoken');
const multer = require('multer');
const { pool } = require('../db');
const {
  ensureNaAiSchemaAndSeed,
  generateGroundedLesson,
  ingestPdfSource,
  ingestYoutubeSource,
  extractQuestionFromImage,
  extractImageQuestionWithFallback,
  transcribeAudio,
} = require('../services/naAiService');
const {
  ensureSessionTables,
  getCourseCatalog,
  searchSessions,
  generateInteractiveSlideDeck,
  clarifySlideConcept,
  synthesizeSpeechMp3,
} = require('../services/naAiSessionService');

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 50 * 1024 * 1024 },
});

// Ensure NA-AI tables exist on first request
router.use(async (_req, _res, next) => {
  await ensureNaAiSchemaAndSeed(pool);
  next();
});

async function userAuth(req, res, next) {
  const header = req.headers.authorization || '';
  if (!header.startsWith('Bearer ')) {
    return res.status(401).json({ error: 'Authentication required' });
  }
  try {
    const token = header.slice(7).trim();
    const payload = jwt.verify(token, process.env.JWT_SECRET);
    const userRes = await pool.query('SELECT id, phone, full_name, is_blocked FROM users WHERE id = $1', [payload.id]);
    if (userRes.rows.length === 0 || userRes.rows[0].is_blocked) {
      return res.status(401).json({ error: 'User not authorized' });
    }
    req.user = userRes.rows[0];
    next();
  } catch {
    return res.status(401).json({ error: 'Invalid or expired token' });
  }
}

function adminAuth(req, res, next) {
  const header = req.headers.authorization || '';
  if (!header.startsWith('Bearer ')) {
    return res.status(401).json({ error: 'Admin auth required' });
  }
  try {
    const token = header.slice(7).trim();
    const payload = jwt.verify(token, process.env.JWT_SECRET);
    if (payload.role !== 'admin') {
      return res.status(403).json({ error: 'Admin access required' });
    }
    req.admin = payload;
    next();
  } catch {
    return res.status(401).json({ error: 'Invalid or expired admin token' });
  }
}

// ==================== STUDENT ROUTES ====================

router.get('/student/curriculum/subjects', userAuth, async (_req, res) => {
  try {
    const { rows } = await pool.query(
      'SELECT * FROM naai_subjects WHERE is_enabled = TRUE ORDER BY display_order ASC, id ASC'
    );
    res.json({ success: true, subjects: rows });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.get('/student/curriculum/classes', userAuth, async (req, res) => {
  try {
    const { subject_id } = req.query;
    const params = [];
    let q = 'SELECT * FROM naai_classes WHERE is_enabled = TRUE';
    if (subject_id) {
      params.push(parseInt(subject_id, 10));
      q += ` AND subject_id = $${params.length}`;
    }
    q += ' ORDER BY display_order ASC, id ASC';
    const { rows } = await pool.query(q, params);
    res.json({ success: true, classes: rows });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.get('/student/curriculum/chapters', userAuth, async (req, res) => {
  try {
    const { subject_id, class_id } = req.query;
    const params = [];
    let q = 'SELECT * FROM naai_chapters WHERE is_enabled = TRUE';
    if (subject_id) {
      params.push(parseInt(subject_id, 10));
      q += ` AND subject_id = $${params.length}`;
    }
    if (class_id) {
      params.push(parseInt(class_id, 10));
      q += ` AND class_id = $${params.length}`;
    }
    q += ' ORDER BY chapter_number ASC, id ASC';
    const { rows } = await pool.query(q, params);
    res.json({ success: true, chapters: rows });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.get('/student/conversations', userAuth, async (req, res) => {
  try {
    const { rows } = await pool.query(
      'SELECT * FROM naai_conversations WHERE user_id = $1 ORDER BY updated_at DESC LIMIT 50',
      [req.user.id]
    );
    res.json({ success: true, conversations: rows });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.get('/student/conversations/:id', userAuth, async (req, res) => {
  try {
    const convId = parseInt(req.params.id, 10);
    const convRes = await pool.query(
      'SELECT * FROM naai_conversations WHERE id = $1 AND user_id = $2',
      [convId, req.user.id]
    );
    if (convRes.rows.length === 0) {
      return res.status(404).json({ error: 'Conversation not found' });
    }
    const msgsRes = await pool.query(
      'SELECT id, role, content, mode, lesson_json as lesson, created_at FROM naai_messages WHERE conversation_id = $1 ORDER BY id ASC',
      [convId]
    );
    res.json({
      success: true,
      ...convRes.rows[0],
      messages: msgsRes.rows,
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.delete('/student/conversations/:id', userAuth, async (req, res) => {
  try {
    const convId = parseInt(req.params.id, 10);
    await pool.query('DELETE FROM naai_conversations WHERE id = $1 AND user_id = $2', [convId, req.user.id]);
    res.json({ success: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.post('/student/transcribe', userAuth, upload.single('audio'), async (req, res) => {
  try {
    let buffer = req.file?.buffer || null;
    let mimeType = req.file?.mimetype || req.body?.audio_mime || 'audio/m4a';
    let filename = req.file?.originalname || 'voice.m4a';

    if (!buffer && req.body?.audio_base64) {
      const clean = String(req.body.audio_base64).replace(/^data:audio\/[a-zA-Z0-9.+-]+;base64,/, '');
      buffer = Buffer.from(clean, 'base64');
    }
    if (!buffer || buffer.length === 0) {
      return res.status(400).json({ error: 'Audio recording is required' });
    }

    const text = await transcribeAudio({ buffer, mimeType, filename });
    res.json({ success: true, text });
  } catch (err) {
    console.error('[NAAI_TRANSCRIBE_ERROR]', err);
    res.status(500).json({ error: err.message || 'Voice transcription failed' });
  }
});

router.post('/student/extract-image', userAuth, upload.single('image'), async (req, res) => {
  try {
    const rawImgB64 = req.file ? req.file.buffer.toString('base64') : req.body?.image_base64 || '';
    const effectiveMime = req.file ? req.file.mimetype : req.body?.image_mime || 'image/jpeg';
    const ocrHint = String(req.body?.ocr_hint || '').trim();

    if (!rawImgB64 && !ocrHint) {
      return res.status(400).json({ error: 'Image or OCR hint is required' });
    }

    const result = await extractImageQuestionWithFallback({
      base64Data: rawImgB64,
      mimeType: effectiveMime,
      ocrHint,
    });
    res.json(result);
  } catch (err) {
    console.warn('[NAAI_EXTRACT_IMAGE_WARN]', err.message);
    res.status(err.statusCode || 500).json({
      success: false,
      requires_vision: Boolean(err.requiresVision),
      raw_ocr: err.rawOcr || '',
      error: err.message || 'Could not extract question from image',
    });
  }
});

router.post('/student/chat', userAuth, upload.single('image'), async (req, res) => {
  try {
    const {
      question = '',
      subject_id,
      class_id = null,
      chapter_id = null,
      mode = 'learn',
      conversation_id = null,
      image_base64 = null,
      image_mime = 'image/jpeg',
    } = req.body || {};

    let effectiveQuestion = String(question || '').trim();
    let extractedQuestion = null;
    const rawImgB64 = req.file ? req.file.buffer.toString('base64') : image_base64;
    const effectiveMime = req.file ? req.file.mimetype : image_mime;

    if (rawImgB64) {
      extractedQuestion = await extractQuestionFromImage({
        base64Data: rawImgB64,
        mimeType: effectiveMime || 'image/jpeg',
        userPrompt: effectiveQuestion,
      });
      effectiveQuestion = extractedQuestion || effectiveQuestion;
    }

    if (!effectiveQuestion) {
      return res.status(400).json({ error: 'Question or image is required' });
    }
    const subjId = subject_id ? parseInt(subject_id, 10) : null;

    let convId = conversation_id ? parseInt(conversation_id, 10) : null;
    if (convId) {
      const check = await pool.query(
        'SELECT id FROM naai_conversations WHERE id = $1 AND user_id = $2',
        [convId, req.user.id]
      );
      if (check.rows.length === 0) convId = null;
    }
    if (!convId) {
      const ins = await pool.query(
        `INSERT INTO naai_conversations (user_id, title, mode, subject_id, class_id, chapter_id)
         VALUES ($1, $2, $3, $4, $5, $6) RETURNING id`,
        [req.user.id, effectiveQuestion.slice(0, 80), mode, subjId, class_id, chapter_id]
      );
      convId = ins.rows[0].id;
    } else {
      await pool.query(
        'UPDATE naai_conversations SET mode = $1, updated_at = CURRENT_TIMESTAMP WHERE id = $2',
        [mode, convId]
      );
    }

    const recentRes = await pool.query(
      'SELECT role, content FROM naai_messages WHERE conversation_id = $1 ORDER BY id DESC LIMIT 6',
      [convId]
    );
    const recentMessages = recentRes.rows.reverse();

    // Save student message
    await pool.query(
      `INSERT INTO naai_messages (conversation_id, role, content, mode)
       VALUES ($1, 'student', $2, $3)`,
      [convId, effectiveQuestion, mode]
    );

    const { lesson, retrieved_sources, validation_warnings } = await generateGroundedLesson(pool, {
      question: effectiveQuestion,
      mode,
      subjectId: subjId,
      classId: class_id ? parseInt(class_id, 10) : null,
      chapterId: chapter_id ? parseInt(chapter_id, 10) : null,
      includeUnpublished: false,
      recentMessages,
    });

    const assistantSummary =
      lesson.blocks?.find((b) => b.type === 'definition' || b.type === 'important_point')?.content ||
      lesson.lesson_title;

    const msgRes = await pool.query(
      `INSERT INTO naai_messages (conversation_id, role, content, mode, lesson_json)
       VALUES ($1, 'assistant', $2, $3, $4) RETURNING id, created_at`,
      [convId, assistantSummary, mode, JSON.stringify(lesson)]
    );

    res.json({
      success: true,
      conversation_id: convId,
      message_id: msgRes.rows[0].id,
      extracted_question: extractedQuestion,
      lesson,
      retrieved_sources,
      validation_warnings,
    });
  } catch (err) {
    console.error('[NAAI_STUDENT_CHAT_ERROR]', err);
    res.status(500).json({ error: 'Failed to generate NA AI lesson' });
  }
});

router.post('/student/feedback', userAuth, async (req, res) => {
  try {
    const { lesson_id = null, rating = 5, comment = '' } = req.body || {};
    await pool.query(
      `INSERT INTO naai_feedback (user_id, lesson_id, rating, comment) VALUES ($1, $2, $3, $4)`,
      [req.user.id, lesson_id, parseInt(rating, 10) || 5, String(comment)]
    );
    res.json({ success: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// ==================== JEET-AI STYLE INTERACTIVE SESSION ROUTES ====================

router.get('/student/catalog', userAuth, async (req, res) => {
  try {
    const courses = await getCourseCatalog(pool, req.user.id);
    res.json({ success: true, courses });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.get('/student/sessions/search', userAuth, async (req, res) => {
  try {
    const q = String(req.query.q || '');
    const sessions = searchSessions(q);
    res.json({ success: true, sessions });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.post('/student/session', userAuth, upload.single('image'), async (req, res) => {
  try {
    const {
      topic = '',
      question = '',
      subject = '',
      chapter = '',
      mode = 'session',
      language = 'english',
      local_hour = null,
      student_name = '',
      conversation_id = null,
      image_base64 = null,
      image_mime = 'image/jpeg',
      vision_hint = '',
    } = req.body || {};

    let effectiveQuestion = String(question || '').trim();
    let extractedQuestion = null;
    let effectiveVisionHint = String(vision_hint || '').trim();
    const rawImgB64 = req.file ? req.file.buffer.toString('base64') : image_base64;
    const effectiveMime = req.file ? req.file.mimetype : image_mime;

    if (rawImgB64) {
      extractedQuestion = await extractQuestionFromImage({
        base64Data: rawImgB64,
        mimeType: effectiveMime || 'image/jpeg',
        userPrompt: effectiveQuestion,
      });
      effectiveQuestion = extractedQuestion || effectiveQuestion;
    }

    let effectiveTopic = String(topic || '').trim();
    if ((!effectiveTopic || effectiveTopic === 'Photo Doubt Solution') && extractedQuestion) {
      effectiveTopic = extractedQuestion.split('\n')[0].replace(/\s+/g, ' ').trim().slice(0, 120);
    }
    if (!effectiveTopic) {
      effectiveTopic = effectiveQuestion;
    }
    if (!effectiveTopic) {
      return res.status(400).json({ error: 'Topic, question, or image is required' });
    }

    const studentName = (req.user.full_name || student_name || 'Student').trim();
    const { deck, grounded_chunks } = await generateInteractiveSlideDeck(pool, {
      topic: effectiveTopic,
      subject,
      chapter,
      mode,
      studentName,
      localHour: local_hour,
      language,
      question: effectiveQuestion,
      visionHint: effectiveVisionHint,
    });

    // Save into conversation history
    let convId = conversation_id ? parseInt(conversation_id, 10) : null;
    if (!convId) {
      const ins = await pool.query(
        `INSERT INTO naai_conversations (user_id, title, mode, subject_id)
         VALUES ($1, $2, $3, NULL) RETURNING id`,
        [req.user.id, deck.session_title.slice(0, 80), mode]
      );
      convId = ins.rows[0].id;
    } else {
      await pool.query(
        'UPDATE naai_conversations SET mode = $1, updated_at = CURRENT_TIMESTAMP WHERE id = $2 AND user_id = $3',
        [mode, convId, req.user.id]
      );
    }

    await pool.query(
      `INSERT INTO naai_messages (conversation_id, role, content, mode)
       VALUES ($1, 'student', $2, $3)`,
      [convId, effectiveTopic, mode]
    );
    await pool.query(
      `INSERT INTO naai_messages (conversation_id, role, content, mode, lesson_json)
       VALUES ($1, 'assistant', $2, $3, $4)`,
      [convId, deck.session_title, mode, JSON.stringify(deck)]
    );

    res.json({
      success: true,
      conversation_id: convId,
      extracted_question: extractedQuestion,
      grounded_chunks,
      deck,
    });
  } catch (err) {
    console.error('[NAAI_SESSION_ERROR]', err);
    res.status(500).json({ error: err.message || 'Failed to generate interactive AI session' });
  }
});

router.post('/student/session/progress', userAuth, async (req, res) => {
  try {
    await ensureSessionTables(pool);
    const {
      session_id,
      course_id = '',
      subject_slug = '',
      chapter_name = '',
      topic_title = '',
      last_slide = 1,
      total_slides = 1,
      completed = false,
    } = req.body || {};
    if (!session_id) return res.status(400).json({ error: 'session_id is required' });

    await pool.query(
      `INSERT INTO naai_session_progress (
         user_id, session_id, course_id, subject_slug, chapter_name, topic_title,
         last_slide, total_slides, completed, updated_at
       ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, CURRENT_TIMESTAMP)
       ON CONFLICT (user_id, session_id) DO UPDATE SET
         last_slide = GREATEST(naai_session_progress.last_slide, EXCLUDED.last_slide),
         total_slides = EXCLUDED.total_slides,
         completed = naai_session_progress.completed OR EXCLUDED.completed,
         updated_at = CURRENT_TIMESTAMP`,
      [
        req.user.id,
        String(session_id),
        String(course_id),
        String(subject_slug),
        String(chapter_name),
        String(topic_title),
        parseInt(last_slide, 10) || 1,
        parseInt(total_slides, 10) || 1,
        Boolean(completed),
      ]
    );
    res.json({ success: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.post('/student/slide-clarify', userAuth, async (req, res) => {
  try {
    const { slide_title = '', slide_points = [], user_doubt = '' } = req.body || {};
    const clarification = await clarifySlideConcept({
      slideTitle: String(slide_title),
      slidePoints: Array.isArray(slide_points) ? slide_points.map(String) : [],
      userDoubt: String(user_doubt || ''),
      studentName: req.user.full_name || 'Student',
    });
    res.json({ success: true, clarification });
  } catch (err) {
    res.status(500).json({ error: err.message || 'Failed to clarify slide' });
  }
});

router.post('/student/tts', userAuth, async (req, res) => {
  try {
    const { text = '', voice = 'coral' } = req.body || {};
    const audioBuf = await synthesizeSpeechMp3({ text, voice });
    if (!audioBuf) {
      return res.status(204).end();
    }
    const isWav = audioBuf.slice(0, 4).toString('ascii') === 'RIFF';
    res.setHeader('Content-Type', isWav ? 'audio/wav' : 'audio/mpeg');
    res.setHeader('Content-Length', audioBuf.length);
    res.setHeader('Cache-Control', 'private, max-age=3600');
    res.send(audioBuf);
  } catch (err) {
    console.warn('[NAAI_TTS_ERROR]', err.message);
    res.status(204).end();
  }
});

// ==================== ADMIN ROUTES ====================

router.get('/admin/overview', adminAuth, async (_req, res) => {
  try {
    const [srcRes, pubRes, chunkRes, revRes, failRes, subjRes] = await Promise.all([
      pool.query('SELECT COUNT(*) FROM naai_knowledge_sources WHERE is_deleted = FALSE'),
      pool.query('SELECT COUNT(*) FROM naai_knowledge_sources WHERE is_deleted = FALSE AND is_published = TRUE'),
      pool.query('SELECT COUNT(*) FROM naai_content_chunks WHERE is_active = TRUE'),
      pool.query(`SELECT COUNT(*) FROM naai_knowledge_sources WHERE is_deleted = FALSE AND processing_status = 'Review Required'`),
      pool.query(`SELECT COUNT(*) FROM naai_processing_jobs WHERE status = 'Failed'`),
      pool.query('SELECT COUNT(*) FROM naai_subjects WHERE is_enabled = TRUE'),
    ]);
    res.json({
      success: true,
      total_sources: parseInt(srcRes.rows[0].count, 10),
      published_sources: parseInt(pubRes.rows[0].count, 10),
      active_chunks: parseInt(chunkRes.rows[0].count, 10),
      pending_review: parseInt(revRes.rows[0].count, 10),
      failed_jobs: parseInt(failRes.rows[0].count, 10),
      enabled_subjects: parseInt(subjRes.rows[0].count, 10),
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.get('/admin/subjects', adminAuth, async (_req, res) => {
  try {
    const { rows } = await pool.query('SELECT * FROM naai_subjects ORDER BY display_order ASC, id ASC');
    res.json({ success: true, subjects: rows });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.post('/admin/subjects', adminAuth, async (req, res) => {
  try {
    const { name, slug, description = '', is_enabled = true } = req.body || {};
    const cleanSlug = (slug || name || '').toLowerCase().replace(/[^a-z0-9]+/g, '-');
    const { rows } = await pool.query(
      `INSERT INTO naai_subjects (name, slug, description, is_enabled)
       VALUES ($1, $2, $3, $4) RETURNING *`,
      [name.trim(), cleanSlug, description, Boolean(is_enabled)]
    );
    res.status(201).json({ success: true, subject: rows[0] });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.put('/admin/subjects/:id', adminAuth, async (req, res) => {
  try {
    const id = parseInt(req.params.id, 10);
    const { name, description, is_enabled } = req.body || {};
    const { rows } = await pool.query(
      `UPDATE naai_subjects
       SET name = COALESCE($1, name),
           description = COALESCE($2, description),
           is_enabled = COALESCE($3, is_enabled)
       WHERE id = $4 RETURNING *`,
      [name ?? null, description ?? null, is_enabled ?? null, id]
    );
    res.json({ success: true, subject: rows[0] });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.get('/admin/classes', adminAuth, async (req, res) => {
  try {
    const { subject_id } = req.query;
    const params = [];
    let q = 'SELECT * FROM naai_classes';
    if (subject_id) {
      params.push(parseInt(subject_id, 10));
      q += ` WHERE subject_id = $1`;
    }
    q += ' ORDER BY display_order ASC, id ASC';
    const { rows } = await pool.query(q, params);
    res.json({ success: true, classes: rows });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.post('/admin/classes', adminAuth, async (req, res) => {
  try {
    const { subject_id, name, description = '' } = req.body || {};
    const { rows } = await pool.query(
      `INSERT INTO naai_classes (subject_id, name, description) VALUES ($1, $2, $3) RETURNING *`,
      [parseInt(subject_id, 10), name.trim(), description]
    );
    res.status(201).json({ success: true, academic_class: rows[0] });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.get('/admin/chapters', adminAuth, async (req, res) => {
  try {
    const { subject_id, class_id } = req.query;
    const params = [];
    const conds = [];
    if (subject_id) {
      params.push(parseInt(subject_id, 10));
      conds.push(`subject_id = $${params.length}`);
    }
    if (class_id) {
      params.push(parseInt(class_id, 10));
      conds.push(`class_id = $${params.length}`);
    }
    let q = 'SELECT * FROM naai_chapters';
    if (conds.length > 0) q += ' WHERE ' + conds.join(' AND ');
    q += ' ORDER BY chapter_number ASC, id ASC';
    const { rows } = await pool.query(q, params);
    res.json({ success: true, chapters: rows });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.post('/admin/chapters', adminAuth, async (req, res) => {
  try {
    const { subject_id, class_id, chapter_number = 1, name, description = '' } = req.body || {};
    const { rows } = await pool.query(
      `INSERT INTO naai_chapters (subject_id, class_id, chapter_number, name, description)
       VALUES ($1, $2, $3, $4, $5) RETURNING *`,
      [parseInt(subject_id, 10), parseInt(class_id, 10), parseInt(chapter_number, 10) || 1, name.trim(), description]
    );
    res.status(201).json({ success: true, chapter: rows[0] });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.get('/admin/sources', adminAuth, async (_req, res) => {
  try {
    const { rows } = await pool.query(
      `SELECT ks.*, s.name as subject_name, c.name as class_name, ch.name as chapter_name,
              (SELECT COUNT(*) FROM naai_content_chunks cc WHERE cc.source_id = ks.id) as chunk_count
       FROM naai_knowledge_sources ks
       LEFT JOIN naai_subjects s ON s.id = ks.subject_id
       LEFT JOIN naai_classes c ON c.id = ks.class_id
       LEFT JOIN naai_chapters ch ON ch.id = ks.chapter_id
       WHERE ks.is_deleted = FALSE
       ORDER BY ks.created_at DESC`
    );
    res.json({ success: true, sources: rows });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.post('/admin/sources/pdf', adminAuth, upload.single('file'), async (req, res) => {
  try {
    if (!req.file) return res.status(400).json({ error: 'PDF file is required' });
    const { subject_id, class_id, chapter_id, title, description = '', page_range = '', tags = '' } = req.body || {};
    const parsedTags = String(tags)
      .split(',')
      .map((t) => t.trim())
      .filter(Boolean);

    const ins = await pool.query(
      `INSERT INTO naai_knowledge_sources (
         title, source_type, subject_id, class_id, chapter_id, description, tags,
         processing_status, is_published, metadata_json, created_by
       ) VALUES ($1, 'pdf', $2, $3, $4, $5, $6, 'Queued', FALSE, $7, $8) RETURNING *`,
      [
        (title || req.file.originalname).trim(),
        parseInt(subject_id, 10),
        parseInt(class_id, 10),
        parseInt(chapter_id, 10),
        description,
        JSON.stringify(parsedTags),
        JSON.stringify({ original_filename: req.file.originalname, page_range }),
        req.admin?.id || null,
      ]
    );
    const source = ins.rows[0];
    await ingestPdfSource(pool, {
      sourceId: source.id,
      subjectId: source.subject_id,
      classId: source.class_id,
      chapterId: source.chapter_id,
      fileBuffer: req.file.buffer,
      pageRange: page_range,
    });
    const updated = await pool.query('SELECT * FROM naai_knowledge_sources WHERE id = $1', [source.id]);
    res.status(201).json({ success: true, source: updated.rows[0] });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.post('/admin/sources/youtube', adminAuth, async (req, res) => {
  try {
    const { subject_id, class_id, chapter_id, title, description = '', youtube_url, tags = [] } = req.body || {};
    if (!youtube_url) return res.status(400).json({ error: 'youtube_url is required' });

    const ins = await pool.query(
      `INSERT INTO naai_knowledge_sources (
         title, source_type, subject_id, class_id, chapter_id, description, tags,
         source_url, processing_status, is_published, created_by
       ) VALUES ($1, 'youtube', $2, $3, $4, $5, $6, $7, 'Queued', FALSE, $8) RETURNING *`,
      [
        (title || 'YouTube Lecture').trim(),
        parseInt(subject_id, 10),
        parseInt(class_id, 10),
        parseInt(chapter_id, 10),
        description,
        JSON.stringify(Array.isArray(tags) ? tags : []),
        youtube_url.trim(),
        req.admin?.id || null,
      ]
    );
    const source = ins.rows[0];
    await ingestYoutubeSource(pool, {
      sourceId: source.id,
      subjectId: source.subject_id,
      classId: source.class_id,
      chapterId: source.chapter_id,
      youtubeUrl: youtube_url.trim(),
      title: source.title,
      description,
    });
    const updated = await pool.query('SELECT * FROM naai_knowledge_sources WHERE id = $1', [source.id]);
    res.status(201).json({ success: true, source: updated.rows[0] });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.post('/admin/sources/:id/publish', adminAuth, async (req, res) => {
  try {
    const id = parseInt(req.params.id, 10);
    const { rows } = await pool.query(
      `UPDATE naai_knowledge_sources SET is_published = TRUE, published_at = CURRENT_TIMESTAMP, updated_at = CURRENT_TIMESTAMP WHERE id = $1 RETURNING *`,
      [id]
    );
    res.json({ success: true, source: rows[0] });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.post('/admin/sources/:id/unpublish', adminAuth, async (req, res) => {
  try {
    const id = parseInt(req.params.id, 10);
    const { rows } = await pool.query(
      `UPDATE naai_knowledge_sources SET is_published = FALSE, updated_at = CURRENT_TIMESTAMP WHERE id = $1 RETURNING *`,
      [id]
    );
    res.json({ success: true, source: rows[0] });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.delete('/admin/sources/:id', adminAuth, async (req, res) => {
  try {
    const id = parseInt(req.params.id, 10);
    await pool.query('DELETE FROM naai_knowledge_sources WHERE id = $1', [id]);
    res.json({ success: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.get('/admin/jobs', adminAuth, async (_req, res) => {
  try {
    const { rows } = await pool.query(
      `SELECT j.*, ks.title as source_title
       FROM naai_processing_jobs j
       LEFT JOIN naai_knowledge_sources ks ON ks.id = j.source_id
       ORDER BY j.created_at DESC LIMIT 100`
    );
    res.json({ success: true, jobs: rows });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.get('/admin/training-logs', adminAuth, async (_req, res) => {
  try {
    const { rows } = await pool.query(
      `SELECT l.*, ks.title as source_title
       FROM naai_training_logs l
       LEFT JOIN naai_knowledge_sources ks ON ks.id = l.source_id
       ORDER BY l.created_at DESC LIMIT 150`
    );
    res.json({ success: true, logs: rows });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.post('/admin/test-ai', adminAuth, async (req, res) => {
  try {
    const {
      question,
      subject_id = 1,
      class_id = null,
      chapter_id = null,
      mode = 'doubt',
      include_unpublished = true,
    } = req.body || {};
    if (!question || !String(question).trim()) {
      return res.status(400).json({ error: 'Question is required' });
    }
    const result = await generateGroundedLesson(pool, {
      question: String(question).trim(),
      mode,
      subjectId: parseInt(subject_id, 10),
      classId: class_id ? parseInt(class_id, 10) : null,
      chapterId: chapter_id ? parseInt(chapter_id, 10) : null,
      includeUnpublished: Boolean(include_unpublished),
    });
    res.json({ success: true, ...result });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.get('/admin/settings', adminAuth, async (_req, res) => {
  try {
    const { rows } = await pool.query('SELECT * FROM naai_settings ORDER BY key ASC');
    const settingsMap = {};
    for (const r of rows) settingsMap[r.key] = r.value_json;
    res.json({ success: true, settings: settingsMap });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

router.put('/admin/settings', adminAuth, async (req, res) => {
  try {
    const { key = 'tutor_config', value_json = {} } = req.body || {};
    await pool.query(
      `INSERT INTO naai_settings (key, value_json, updated_at)
       VALUES ($1, $2, CURRENT_TIMESTAMP)
       ON CONFLICT (key) DO UPDATE SET value_json = EXCLUDED.value_json, updated_at = CURRENT_TIMESTAMP`,
      [key, JSON.stringify(value_json)]
    );
    res.json({ success: true });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

module.exports = router;

