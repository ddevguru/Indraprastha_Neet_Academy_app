const fs = require('fs');
const path = require('path');
const pdfParse = require('pdf-parse');

const VALIDATED_SVG_DIAGRAMS = [
  {
    id: 'taxonomic_hierarchy',
    caption: 'Taxonomic Hierarchy (Species to Kingdom)',
    keywords: ['taxonomy', 'taxonomic', 'hierarchy', 'kingdom', 'phylum', 'genus', 'species', 'category', 'categories', 'taxon', 'taxa'],
  },
  {
    id: 'binomial_nomenclature',
    caption: 'Binomial Nomenclature Rules (Mangifera indica Linn.)',
    keywords: ['binomial', 'nomenclature', 'linnaeus', 'scientific name', 'mangifera', 'indica', 'epithet', 'icbn', 'iczn'],
  },
  {
    id: 'living_characteristics_flowchart',
    caption: 'Characteristics of Living Organisms',
    keywords: ['living', 'growth', 'reproduction', 'metabolism', 'consciousness', 'defining', 'homeostasis'],
  },
  {
    id: 'chloroplast_structure',
    caption: 'Ultrastructure of Chloroplast',
    keywords: ['chloroplast', 'thylakoid', 'granum', 'grana', 'stroma'],
  },
  {
    id: 'photosynthesis_light_dark_reaction',
    caption: 'Light & Dark Reactions of Photosynthesis',
    keywords: ['photosynthesis', 'light reaction', 'calvin', 'atp', 'nadph', 'rubisco'],
  },
];

let _schemaReady = false;

async function ensureNaAiSchemaAndSeed(pool) {
  if (_schemaReady) return;
  try {
    await pool.query(`
      CREATE TABLE IF NOT EXISTS naai_subjects (
        id SERIAL PRIMARY KEY,
        name VARCHAR(100) NOT NULL,
        slug VARCHAR(100) UNIQUE NOT NULL,
        description TEXT DEFAULT '',
        is_enabled BOOLEAN DEFAULT TRUE,
        ai_config JSONB DEFAULT '{}'::jsonb,
        display_order INTEGER DEFAULT 0,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS naai_classes (
        id SERIAL PRIMARY KEY,
        subject_id INTEGER NOT NULL REFERENCES naai_subjects(id) ON DELETE CASCADE,
        name VARCHAR(100) NOT NULL,
        description TEXT DEFAULT '',
        is_enabled BOOLEAN DEFAULT TRUE,
        display_order INTEGER DEFAULT 0
      );

      CREATE TABLE IF NOT EXISTS naai_chapters (
        id SERIAL PRIMARY KEY,
        subject_id INTEGER NOT NULL REFERENCES naai_subjects(id) ON DELETE CASCADE,
        class_id INTEGER NOT NULL REFERENCES naai_classes(id) ON DELETE CASCADE,
        chapter_number INTEGER DEFAULT 1,
        name VARCHAR(160) NOT NULL,
        description TEXT DEFAULT '',
        is_enabled BOOLEAN DEFAULT TRUE
      );

      CREATE TABLE IF NOT EXISTS naai_knowledge_sources (
        id SERIAL PRIMARY KEY,
        title VARCHAR(255) NOT NULL,
        source_type VARCHAR(30) NOT NULL,
        subject_id INTEGER NOT NULL REFERENCES naai_subjects(id) ON DELETE CASCADE,
        class_id INTEGER NOT NULL REFERENCES naai_classes(id) ON DELETE CASCADE,
        chapter_id INTEGER NOT NULL REFERENCES naai_chapters(id) ON DELETE CASCADE,
        topic_id INTEGER,
        description TEXT DEFAULT '',
        tags JSONB DEFAULT '[]'::jsonb,
        source_url TEXT,
        current_version_number INTEGER DEFAULT 1,
        processing_status VARCHAR(40) DEFAULT 'Queued',
        is_published BOOLEAN DEFAULT FALSE,
        is_deleted BOOLEAN DEFAULT FALSE,
        metadata_json JSONB DEFAULT '{}'::jsonb,
        created_by INTEGER,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        published_at TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS naai_content_chunks (
        id SERIAL PRIMARY KEY,
        source_id INTEGER NOT NULL REFERENCES naai_knowledge_sources(id) ON DELETE CASCADE,
        subject_id INTEGER NOT NULL,
        class_id INTEGER NOT NULL,
        chapter_id INTEGER NOT NULL,
        content_type VARCHAR(40) DEFAULT 'text',
        text_content TEXT NOT NULL,
        page_number INTEGER,
        timestamp_start INTEGER,
        timestamp_end INTEGER,
        token_count INTEGER DEFAULT 0,
        tsv TSVECTOR,
        is_active BOOLEAN DEFAULT TRUE,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      );

      CREATE INDEX IF NOT EXISTS idx_naai_chunks_tsv ON naai_content_chunks USING GIN(tsv);
      CREATE INDEX IF NOT EXISTS idx_naai_chunks_scope ON naai_content_chunks(subject_id, class_id, chapter_id, is_active);

      CREATE TABLE IF NOT EXISTS naai_processing_jobs (
        id SERIAL PRIMARY KEY,
        source_id INTEGER NOT NULL REFERENCES naai_knowledge_sources(id) ON DELETE CASCADE,
        job_type VARCHAR(50) NOT NULL,
        status VARCHAR(40) DEFAULT 'Queued',
        progress_percent INTEGER DEFAULT 0,
        error_message TEXT,
        stats_json JSONB DEFAULT '{}'::jsonb,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        completed_at TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS naai_training_logs (
        id SERIAL PRIMARY KEY,
        job_id INTEGER,
        source_id INTEGER NOT NULL REFERENCES naai_knowledge_sources(id) ON DELETE CASCADE,
        level VARCHAR(20) DEFAULT 'INFO',
        stage VARCHAR(60) DEFAULT 'ingest',
        message TEXT NOT NULL,
        details_json JSONB DEFAULT '{}'::jsonb,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS naai_conversations (
        id SERIAL PRIMARY KEY,
        user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        title VARCHAR(200) NOT NULL,
        mode VARCHAR(30) DEFAULT 'learn',
        subject_id INTEGER NOT NULL,
        class_id INTEGER,
        chapter_id INTEGER,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS naai_messages (
        id SERIAL PRIMARY KEY,
        conversation_id INTEGER NOT NULL REFERENCES naai_conversations(id) ON DELETE CASCADE,
        role VARCHAR(20) NOT NULL,
        content TEXT NOT NULL,
        mode VARCHAR(30) DEFAULT 'learn',
        lesson_json JSONB,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS naai_feedback (
        id SERIAL PRIMARY KEY,
        user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        lesson_id INTEGER,
        rating INTEGER NOT NULL,
        comment TEXT DEFAULT '',
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      );

      CREATE TABLE IF NOT EXISTS naai_settings (
        key VARCHAR(100) PRIMARY KEY,
        value_json JSONB DEFAULT '{}'::jsonb,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      );
    `);

    // Seed default subjects if empty
    const subjCount = await pool.query('SELECT COUNT(*) FROM naai_subjects');
    if (parseInt(subjCount.rows[0].count, 10) === 0) {
      await pool.query(`
        INSERT INTO naai_subjects (name, slug, description, is_enabled, display_order) VALUES
          ('Biology', 'biology', 'NCERT + Allen Grounded NEET Biology AI Tutor', TRUE, 1),
          ('Physics', 'physics', 'NEET Physics Concept & Formula Tutor', TRUE, 2),
          ('Chemistry', 'chemistry', 'NCERT Physical, Organic & Inorganic Chemistry Tutor', TRUE, 3)
        ON CONFLICT (slug) DO NOTHING
      `);

      const subjs = (await pool.query('SELECT id, slug FROM naai_subjects ORDER BY id ASC')).rows;
      for (const s of subjs) {
        const c11 = await pool.query(
          `INSERT INTO naai_classes (subject_id, name, description, is_enabled, display_order)
           VALUES ($1, 'Class 11', 'NEET Class 11 Syllabus', TRUE, 1) RETURNING id`,
          [s.id]
        );
        const c12 = await pool.query(
          `INSERT INTO naai_classes (subject_id, name, description, is_enabled, display_order)
           VALUES ($1, 'Class 12', 'NEET Class 12 Syllabus', TRUE, 2) RETURNING id`,
          [s.id]
        );
        if (s.slug === 'biology') {
          await pool.query(
            `INSERT INTO naai_chapters (subject_id, class_id, chapter_number, name, description, is_enabled) VALUES
              ($1, $2, 1, 'The Living World', 'Diversity, Taxonomy, Nomenclature & Taxonomic Categories', TRUE),
              ($1, $2, 2, 'Biological Classification', 'Five Kingdom Classification, Monera, Protista, Fungi', TRUE),
              ($1, $2, 3, 'Plant Kingdom', 'Algae, Bryophytes, Pteridophytes, Gymnosperms', TRUE),
              ($1, $2, 4, 'Animal Kingdom', 'Basis of Classification & Phyla', TRUE),
              ($1, $3, 1, 'Sexual Reproduction in Flowering Plants', 'Pollination, Double Fertilization & Embryo', TRUE)
            `,
            [s.id, c11.rows[0].id, c12.rows[0].id]
          );
        } else {
          await pool.query(
            `INSERT INTO naai_chapters (subject_id, class_id, chapter_number, name, description, is_enabled) VALUES
              ($1, $2, 1, 'Chapter 1: Foundation & Core Concepts', 'Class 11 Core Concepts', TRUE),
              ($1, $3, 1, 'Chapter 1: Advanced NEET Concepts', 'Class 12 Core Concepts', TRUE)
            `,
            [s.id, c11.rows[0].id, c12.rows[0].id]
          );
        }
      }
    }

    // Seed default settings
    await pool.query(`
      INSERT INTO naai_settings (key, value_json) VALUES
        ('tutor_config', '{"grounding_strict": true, "default_language": "English", "max_chunks": 6, "voice_enabled": true}'::jsonb)
      ON CONFLICT (key) DO NOTHING
    `);

    // Seed initial Ch 1 bundle if naai_knowledge_sources is empty
    const srcCount = await pool.query('SELECT COUNT(*) FROM naai_knowledge_sources');
    if (parseInt(srcCount.rows[0].count, 10) === 0) {
      const seedPath = path.join(__dirname, '../../data/naai_seed_ch1.json');
      if (fs.existsSync(seedPath)) {
        const bundle = JSON.parse(fs.readFileSync(seedPath, 'utf8'));
        const bioSubj = await pool.query(`SELECT id FROM naai_subjects WHERE slug = 'biology' LIMIT 1`);
        if (bioSubj.rows.length > 0) {
          const subjectId = bioSubj.rows[0].id;
          const clsRes = await pool.query(
            `SELECT id FROM naai_classes WHERE subject_id = $1 ORDER BY id ASC LIMIT 1`,
            [subjectId]
          );
          const classId = clsRes.rows[0]?.id;
          const chRes = await pool.query(
            `SELECT id FROM naai_chapters WHERE subject_id = $1 AND class_id = $2 ORDER BY chapter_number ASC LIMIT 1`,
            [subjectId, classId]
          );
          const chapterId = chRes.rows[0]?.id;

          if (classId && chapterId && Array.isArray(bundle)) {
            for (const item of bundle) {
              const insSrc = await pool.query(
                `INSERT INTO naai_knowledge_sources (
                   title, source_type, subject_id, class_id, chapter_id, description, tags,
                   source_url, processing_status, is_published, published_at
                 ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, 'Ready', TRUE, CURRENT_TIMESTAMP)
                 RETURNING id`,
                [
                  item.title,
                  item.source_type || 'pdf',
                  subjectId,
                  classId,
                  chapterId,
                  item.description || '',
                  JSON.stringify(item.tags || []),
                  item.source_url || null,
                ]
              );
              const sourceId = insSrc.rows[0].id;
              const chunks = Array.isArray(item.chunks) ? item.chunks : [];
              for (const ch of chunks) {
                const txt = (ch.text_content || '').trim();
                if (!txt) continue;
                await pool.query(
                  `INSERT INTO naai_content_chunks (
                     source_id, subject_id, class_id, chapter_id, content_type,
                     text_content, page_number, timestamp_start, timestamp_end, token_count, tsv, is_active
                   ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, to_tsvector('english', $6), TRUE)`,
                  [
                    sourceId,
                    subjectId,
                    classId,
                    chapterId,
                    ch.content_type || 'text',
                    txt,
                    ch.page_number || null,
                    ch.timestamp_start || null,
                    ch.timestamp_end || null,
                    ch.token_count || txt.split(/\s+/).length,
                  ]
                );
              }
              await pool.query(
                `INSERT INTO naai_processing_jobs (source_id, job_type, status, progress_percent, stats_json, completed_at)
                 VALUES ($1, 'seed_bundle', 'Completed', 100, $2, CURRENT_TIMESTAMP)`,
                [sourceId, JSON.stringify({ chunks_created: chunks.length })]
              );
              await pool.query(
                `INSERT INTO naai_training_logs (source_id, level, stage, message)
                 VALUES ($1, 'INFO', 'complete', $2)`,
                [sourceId, `Auto-seeded ${chunks.length} grounded chunks for ${item.title}`]
              );
            }
          }
        }
      }
    }

    _schemaReady = true;
  } catch (err) {
    console.error('[NAAI_SCHEMA_ERROR]', err);
  }
}

function _contextualizeQuery(question, recentMessages = []) {
  if (!recentMessages || recentMessages.length === 0) return question;
  const qLower = question.toLowerCase().trim();
  const words = qLower.split(/\s+/);
  const cues = ['it', 'its', 'this', 'that', 'they', 'their', 'more', 'detail', 'diagram', 'example', 'explain'];
  if (words.length <= 6 || cues.some((c) => new RegExp(`\\b${c}\\b`).test(qLower))) {
    const lastStudent = [...recentMessages].reverse().find((m) => m.role === 'student');
    if (lastStudent && lastStudent.content) {
      return `${lastStudent.content} ${question}`;
    }
  }
  return question;
}

async function hybridRetrieve(pool, { question, subjectId, classId, chapterId, includeUnpublished = false, limit = 6 }) {
  const params = [question, subjectId];
  let where = `c.is_active = TRUE AND ks.is_deleted = FALSE AND c.subject_id = $2`;
  if (!includeUnpublished) {
    where += ` AND ks.is_published = TRUE`;
  }
  if (classId) {
    params.push(classId);
    where += ` AND c.class_id = $${params.length}`;
  }
  if (chapterId) {
    params.push(chapterId);
    where += ` AND c.chapter_id = $${params.length}`;
  }

  // Extract keywords for fallback ILIKE matching if FTS returns few rows
  const stopWords = new Set(['what', 'is', 'are', 'the', 'of', 'in', 'a', 'an', 'to', 'and', 'for', 'how', 'why', 'explain', 'define', 'tell', 'me', 'about', 'with']);
  const keywords = question
    .toLowerCase()
    .replace(/[^a-z0-9\s]/g, ' ')
    .split(/\s+/)
    .filter((w) => w.length >= 3 && !stopWords.has(w))
    .slice(0, 6);

  const ftsRes = await pool.query(
    `SELECT c.id as chunk_id, c.source_id, ks.title as source_title, ks.source_type,
            c.content_type, c.text_content, c.page_number, c.timestamp_start,
            ts_rank(c.tsv, plainto_tsquery('english', $1)) as fts_score
     FROM naai_content_chunks c
     JOIN naai_knowledge_sources ks ON ks.id = c.source_id
     WHERE ${where}
       AND c.tsv @@ plainto_tsquery('english', $1)
     ORDER BY fts_score DESC
     LIMIT ${limit * 2}`,
    params
  );

  let rows = ftsRes.rows;

  // Fallback keyword search if FTS returned < 3 chunks
  if (rows.length < 3 && keywords.length > 0) {
    const kwParams = [...params.slice(1)]; // without $1 question
    const kwConds = keywords.map((kw) => {
      kwParams.push(`%${kw}%`);
      return `c.text_content ILIKE $${kwParams.length}`;
    });
    const whereKw = where.replace(/\$2/g, '$1').replace(/\$3/g, '$2').replace(/\$4/g, '$3');
    const kwRes = await pool.query(
      `SELECT c.id as chunk_id, c.source_id, ks.title as source_title, ks.source_type,
              c.content_type, c.text_content, c.page_number, c.timestamp_start,
              0.25 as fts_score
       FROM naai_content_chunks c
       JOIN naai_knowledge_sources ks ON ks.id = c.source_id
       WHERE ${whereKw} AND (${kwConds.join(' OR ')})
       LIMIT ${limit * 2}`,
      kwParams
    );
    const seen = new Set(rows.map((r) => r.chunk_id));
    for (const r of kwRes.rows) {
      if (!seen.has(r.chunk_id)) {
        rows.push(r);
        seen.add(r.chunk_id);
      }
    }
  }

  // Score by keyword hits + FTS
  const scored = rows.map((r) => {
    const lower = (r.text_content || '').toLowerCase();
    let kwHits = 0;
    for (const kw of keywords) {
      if (lower.includes(kw)) kwHits++;
    }
    const kwScore = keywords.length > 0 ? kwHits / keywords.length : 0;
    const ftsScore = parseFloat(r.fts_score || 0);
    const combinedScore = parseFloat((ftsScore * 0.55 + kwScore * 0.45).toFixed(4));
    const citationLabel =
      r.source_type === 'youtube' && r.timestamp_start != null
        ? `${r.source_title} (${Math.floor(r.timestamp_start / 60)}:${String(r.timestamp_start % 60).padStart(2, '0')})`
        : `${r.source_title}${r.page_number ? ` (p.${r.page_number})` : ''}`;

    return {
      ...r,
      vector_score: parseFloat(kwScore.toFixed(4)),
      fts_score: parseFloat(ftsScore.toFixed(4)),
      combined_score: combinedScore,
      citation_label: citationLabel,
    };
  });

  scored.sort((a, b) => b.combined_score - a.combined_score);
  return scored.slice(0, limit);
}

function _pickDiagram(text) {
  const lower = text.toLowerCase();
  let best = null;
  let bestHits = 0;
  for (const d of VALIDATED_SVG_DIAGRAMS) {
    const hits = d.keywords.filter((k) => lower.includes(k)).length;
    if (hits > bestHits) {
      bestHits = hits;
      best = d;
    }
  }
  return bestHits >= 1 ? best : null;
}

function _splitCleanSentences(text) {
  return text
    .replace(/\r\n/g, '\n')
    .replace(/Reprint\s*\d{4}-\d{2}/gi, '')
    .replace(/www\.[A-Za-z0-9.\-_]+/gi, '')
    .split(/(?<=[.!?])\s+|\n•\s*|\n-\s*/)
    .map((s) => s.replace(/\s+/g, ' ').trim())
    .filter((s) => s.length >= 25 && s.length <= 340);
}

async function generateGroundedLesson(pool, {
  question,
  mode = 'learn',
  subjectId,
  classId,
  chapterId,
  includeUnpublished = false,
  recentMessages = [],
}) {
  const subjRes = await pool.query('SELECT name FROM naai_subjects WHERE id = $1', [subjectId]);
  const subjectName = subjRes.rows[0]?.name || 'Biology';
  let chapterName = 'Selected Chapter';
  if (chapterId) {
    const chRes = await pool.query('SELECT name FROM naai_chapters WHERE id = $1', [chapterId]);
    if (chRes.rows[0]?.name) chapterName = chRes.rows[0].name;
  }

  const effectiveQuery = _contextualizeQuery(question, recentMessages);
  const chunks = await hybridRetrieve(pool, {
    question: effectiveQuery,
    subjectId,
    classId,
    chapterId,
    includeUnpublished,
    limit: 6,
  });

  if (chunks.length === 0) {
    return {
      lesson: {
        schema_version: '2.0',
        lesson_title: question.slice(0, 80),
        subject: subjectName,
        chapter: chapterName,
        mode,
        language: 'English',
        is_grounded: false,
        missing_info: true,
        conflict_warning: null,
        blocks: [
          {
            id: 'blk_missing_1',
            type: 'important_point',
            title: 'Grounded Knowledge Notice',
            content:
              'No published NCERT/Academy knowledge chunks matched this query in the selected chapter yet. Please upload and publish PDF or YouTube study material from the Admin NA AI Studio, or try another topic from this chapter.',
            narration:
              'I could not find grounded material for this question in the selected chapter yet. Please upload and publish study material in the Admin NA AI Studio.',
            duration_estimate: 6,
            source_refs: [],
          },
        ],
      },
      retrieved_sources: [],
      validation_warnings: ['No matching published knowledge chunks found for this scope.'],
    };
  }

  const sourceRefs = chunks.slice(0, 4).map((c) => ({
    source_id: c.source_id,
    source_title: c.source_title,
    source_type: c.source_type,
    page_number: c.page_number,
    timestamp_start: c.timestamp_start,
    citation_label: c.citation_label,
  }));

  const combinedText = chunks.map((c) => c.text_content).join('\n');
  const sentences = _splitCleanSentences(combinedText);

  const headingTitle = question.replace(/[?!.]+$/, '').trim();
  const defSentence = sentences[0] || chunks[0].text_content.slice(0, 260);
  const keyBullets = sentences.slice(1, 6);
  const importantPoints = sentences.slice(6, 9);

  const blocks = [
    {
      id: 'blk_1',
      type: 'heading',
      title: headingTitle,
      content: `${subjectName} • ${chapterName} (${mode.toUpperCase()} MODE)`,
      narration: `Welcome! Let us understand ${headingTitle} from ${chapterName}.`,
      duration_estimate: 5,
      source_refs: sourceRefs.slice(0, 2),
    },
    {
      id: 'blk_2',
      type: 'definition',
      title: 'Core Concept',
      content: defSentence,
      narration: defSentence,
      duration_estimate: Math.max(5, Math.ceil(defSentence.split(/\s+/).length / 2.2)),
      source_refs: sourceRefs.slice(0, 2),
    },
  ];

  if (keyBullets.length > 0) {
    const bulletNarration = `Key points to remember: ${keyBullets.join('. ')}`;
    blocks.push({
      id: 'blk_3',
      type: 'bullet_list',
      title: mode === 'revision' ? 'Quick Revision Points' : 'Detailed Breakdown',
      items: keyBullets,
      narration: bulletNarration,
      duration_estimate: Math.max(6, Math.ceil(bulletNarration.split(/\s+/).length / 2.2)),
      source_refs: sourceRefs.slice(0, 3),
    });
  }

  const matchedDiagram = _pickDiagram(`${effectiveQuery} ${combinedText.slice(0, 600)}`);
  if (matchedDiagram) {
    blocks.push({
      id: 'blk_diag',
      type: 'diagram',
      title: matchedDiagram.caption,
      diagram_id: matchedDiagram.id,
      diagram_caption: matchedDiagram.caption,
      narration: `Look at the diagram for ${matchedDiagram.caption} on the whiteboard to visualize this concept clearly.`,
      duration_estimate: 6,
      source_refs: sourceRefs.slice(0, 1),
    });
  }

  if (importantPoints.length > 0) {
    const impText = importantPoints.join(' ');
    blocks.push({
      id: 'blk_4',
      type: 'important_point',
      title: 'High-Yield NEET Point',
      content: impText,
      narration: `Important NEET exam point: ${impText}`,
      duration_estimate: Math.max(5, Math.ceil(impText.split(/\s+/).length / 2.2)),
      source_refs: sourceRefs.slice(0, 2),
    });
  }

  // Summary block
  const summaryText =
    sentences.length > 1
      ? `In summary: ${defSentence} Remember ${keyBullets[0] || ''}`
      : defSentence;
  blocks.push({
    id: 'blk_summary',
    type: 'summary',
    title: 'Quick Summary',
    content: summaryText,
    narration: summaryText,
    duration_estimate: Math.max(5, Math.ceil(summaryText.split(/\s+/).length / 2.2)),
    source_refs: sourceRefs,
  });

  blocks.push({
    id: 'blk_refs',
    type: 'source_reference',
    title: 'Grounded Sources',
    items: sourceRefs.map((r) => r.citation_label),
    narration: `This lesson is grounded strictly in ${sourceRefs.map((r) => r.source_title).filter((v, i, a) => a.indexOf(v) === i).join(' and ')}.`,
    duration_estimate: 4,
    source_refs: sourceRefs,
  });

  const retrievedSources = chunks.map((c) => ({
    chunk_id: c.chunk_id,
    source_id: c.source_id,
    source_title: c.source_title,
    citation_label: c.citation_label,
    vector_score: c.vector_score,
    fts_score: c.fts_score,
    combined_score: c.combined_score,
    excerpt: (c.text_content || '').slice(0, 240),
  }));

  return {
    lesson: {
      schema_version: '2.0',
      lesson_title: headingTitle,
      subject: subjectName,
      chapter: chapterName,
      mode,
      language: 'English',
      is_grounded: true,
      missing_info: false,
      conflict_warning: null,
      blocks,
    },
    retrieved_sources: retrievedSources,
    validation_warnings: [],
  };
}

function _chunkText(text, maxWords = 320) {
  const words = text.replace(/\s+/g, ' ').trim().split(' ').filter(Boolean);
  const chunks = [];
  let i = 0;
  while (i < words.length) {
    const slice = words.slice(i, i + maxWords).join(' ');
    if (slice.trim().length > 20) chunks.push(slice.trim());
    i += Math.max(1, maxWords - 40); // slight overlap
  }
  return chunks;
}

async function ingestPdfSource(pool, { sourceId, subjectId, classId, chapterId, fileBuffer, pageRange }) {
  const jobRes = await pool.query(
    `INSERT INTO naai_processing_jobs (source_id, job_type, status, progress_percent)
     VALUES ($1, 'pdf_ingestion', 'Processing', 15) RETURNING id`,
    [sourceId]
  );
  const jobId = jobRes.rows[0].id;

  try {
    await pool.query(
      `INSERT INTO naai_training_logs (job_id, source_id, level, stage, message)
       VALUES ($1, $2, 'INFO', 'extract', 'Extracting text from uploaded PDF...')`,
      [jobId, sourceId]
    );

    const parsed = await pdfParse(fileBuffer);
    const fullText = (parsed.text || '').trim();
    const chunks = _chunkText(fullText, 320);

    let startPage = 1;
    if (pageRange && /^\d+/.test(pageRange.trim())) {
      startPage = parseInt(pageRange.trim().split('-')[0], 10) || 1;
    }

    for (let idx = 0; idx < chunks.length; idx++) {
      const approxPage = startPage + Math.floor(idx / 2);
      await pool.query(
        `INSERT INTO naai_content_chunks (
           source_id, subject_id, class_id, chapter_id, content_type,
           text_content, page_number, token_count, tsv, is_active
         ) VALUES ($1, $2, $3, $4, 'text', $5, $6, $7, to_tsvector('english', $5), TRUE)`,
        [sourceId, subjectId, classId, chapterId, chunks[idx], approxPage, chunks[idx].split(/\s+/).length]
      );
    }

    await pool.query(
      `UPDATE naai_knowledge_sources
       SET processing_status = 'Ready', updated_at = CURRENT_TIMESTAMP
       WHERE id = $1`,
      [sourceId]
    );
    await pool.query(
      `UPDATE naai_processing_jobs
       SET status = 'Completed', progress_percent = 100, stats_json = $1, completed_at = CURRENT_TIMESTAMP
       WHERE id = $2`,
      [JSON.stringify({ chunks_created: chunks.length, pages: parsed.numpages || 1 }), jobId]
    );
    await pool.query(
      `INSERT INTO naai_training_logs (job_id, source_id, level, stage, message)
       VALUES ($1, $2, 'INFO', 'complete', $3)`,
      [jobId, sourceId, `Indexed ${chunks.length} grounded chunks from PDF (${parsed.numpages || 1} pages).`]
    );
  } catch (err) {
    await pool.query(
      `UPDATE naai_knowledge_sources SET processing_status = 'Failed' WHERE id = $1`,
      [sourceId]
    );
    await pool.query(
      `UPDATE naai_processing_jobs SET status = 'Failed', error_message = $1 WHERE id = $2`,
      [err.message, jobId]
    );
    await pool.query(
      `INSERT INTO naai_training_logs (job_id, source_id, level, stage, message)
       VALUES ($1, $2, 'ERROR', 'extract', $3)`,
      [jobId, sourceId, err.message]
    );
  }
}

async function ingestYoutubeSource(pool, { sourceId, subjectId, classId, chapterId, youtubeUrl, title, description }) {
  const jobRes = await pool.query(
    `INSERT INTO naai_processing_jobs (source_id, job_type, status, progress_percent)
     VALUES ($1, 'youtube_ingestion', 'Processing', 25) RETURNING id`,
    [sourceId]
  );
  const jobId = jobRes.rows[0].id;

  try {
    let summaryText = `${title}. ${description || ''} YouTube Lecture URL: ${youtubeUrl}.`;
    try {
      const oembedRes = await fetch(`https://www.youtube.com/oembed?url=${encodeURIComponent(youtubeUrl)}&format=json`);
      if (oembedRes.ok) {
        const meta = await oembedRes.json();
        summaryText = `${meta.title || title} by ${meta.author_name || 'Faculty'}. ${description || ''}`;
      }
    } catch (_) {}

    const chunks = _chunkText(summaryText, 250);
    for (let idx = 0; idx < chunks.length; idx++) {
      await pool.query(
        `INSERT INTO naai_content_chunks (
           source_id, subject_id, class_id, chapter_id, content_type,
           text_content, timestamp_start, token_count, tsv, is_active
         ) VALUES ($1, $2, $3, $4, 'youtube', $5, $6, $7, to_tsvector('english', $5), TRUE)`,
        [sourceId, subjectId, classId, chapterId, chunks[idx], idx * 60, chunks[idx].split(/\s+/).length]
      );
    }

    await pool.query(
      `UPDATE naai_knowledge_sources SET processing_status = 'Ready', updated_at = CURRENT_TIMESTAMP WHERE id = $1`,
      [sourceId]
    );
    await pool.query(
      `UPDATE naai_processing_jobs SET status = 'Completed', progress_percent = 100, stats_json = $1, completed_at = CURRENT_TIMESTAMP WHERE id = $2`,
      [JSON.stringify({ chunks_created: chunks.length }), jobId]
    );
    await pool.query(
      `INSERT INTO naai_training_logs (job_id, source_id, level, stage, message)
       VALUES ($1, $2, 'INFO', 'complete', $3)`,
      [jobId, sourceId, `Indexed YouTube lecture (${chunks.length} chunks).`]
    );
  } catch (err) {
    await pool.query(`UPDATE naai_knowledge_sources SET processing_status = 'Failed' WHERE id = $1`, [sourceId]);
    await pool.query(`UPDATE naai_processing_jobs SET status = 'Failed', error_message = $1 WHERE id = $2`, [err.message, jobId]);
  }
}

module.exports = {
  ensureNaAiSchemaAndSeed,
  hybridRetrieve,
  generateGroundedLesson,
  ingestPdfSource,
  ingestYoutubeSource,
};

