const fs = require('fs');
const path = require('path');
const pdfParse = require('pdf-parse');

let _cachedWorkingGeminiModel = null;
let _cachedGeminiModels = [];
let _cachedGeminiModelsExpiry = 0;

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
        subject_id INTEGER,
        class_id INTEGER,
        chapter_id INTEGER,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      );
      ALTER TABLE naai_conversations ALTER COLUMN subject_id DROP NOT NULL;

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

    // Seed Organic Chemistry Module 03 if Chemistry has no knowledge sources yet
    const chemSubj = await pool.query(`SELECT id FROM naai_subjects WHERE slug = 'chemistry' LIMIT 1`);
    if (chemSubj.rows.length > 0) {
      const chemSubjectId = chemSubj.rows[0].id;
      const chemSrcCount = await pool.query(
        'SELECT COUNT(*) FROM naai_knowledge_sources WHERE subject_id = $1 AND is_deleted = FALSE',
        [chemSubjectId]
      );
      if (parseInt(chemSrcCount.rows[0].count, 10) === 0) {
        const chemSeedPath = path.join(__dirname, '../../data/naai_seed_chem.json');
        if (fs.existsSync(chemSeedPath)) {
          const chemBundle = JSON.parse(fs.readFileSync(chemSeedPath, 'utf8'));
          const clsRes = await pool.query(
            `SELECT id FROM naai_classes WHERE subject_id = $1 ORDER BY id ASC LIMIT 1`,
            [chemSubjectId]
          );
          const classId = clsRes.rows[0]?.id;
          let chRes = await pool.query(
            `SELECT id FROM naai_chapters WHERE subject_id = $1 AND name ILIKE '%Classification & Nomenclature%' LIMIT 1`,
            [chemSubjectId]
          );
          if (chRes.rows.length === 0 && classId) {
            chRes = await pool.query(
              `INSERT INTO naai_chapters (subject_id, class_id, chapter_number, name, description, is_enabled)
               VALUES ($1, $2, 2, 'Organic Chemistry: Classification & Nomenclature', 'IUPAC Name System, Bond Line Notation & Cyclic Compounds', TRUE)
               RETURNING id`,
              [chemSubjectId, classId]
            );
          }
          const chapterId = chRes.rows[0]?.id;
          if (classId && chapterId && Array.isArray(chemBundle)) {
            for (const item of chemBundle) {
              const insSrc = await pool.query(
                `INSERT INTO naai_knowledge_sources (
                   title, source_type, subject_id, class_id, chapter_id, description, tags,
                   source_url, processing_status, is_published, published_at
                 ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, 'Ready', TRUE, CURRENT_TIMESTAMP)
                 RETURNING id`,
                [
                  item.title,
                  item.source_type || 'pdf',
                  chemSubjectId,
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
                    chemSubjectId,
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
  const cues = [
    'it', 'its', 'this', 'that', 'they', 'their', 'more', 'detail',
    'diagram', 'figure', 'similar', 'question', 'questions', 'mcq', 'pyq',
    'example', 'examples', 'explain', 'iska', 'uska', 'batao', 'dikhao',
  ];
  if (words.length <= 8 || cues.some((c) => new RegExp(`\\b${c}\\b`).test(qLower))) {
    const lastStudent = [...recentMessages].reverse().find((m) => m.role === 'student');
    if (lastStudent && lastStudent.content) {
      return `${lastStudent.content} ${question}`;
    }
  }
  return question;
}

function _stripMcqOptionsForSearch(question) {
  const q = String(question || '');
  const splitPatterns = [
    /(?<!Assertion\s)(?<!Reason\s)\((?:a|1)\)\s+(?!:)/i,
    /(?:^|\n|\s)(?:a|1)\)\s+/i,
    /(?:^|\n)\s*A\.\s+/,
  ];
  for (const pat of splitPatterns) {
    const parts = q.split(pat);
    if (parts.length > 1 && parts[0].trim().length >= 8) {
      return parts[0].trim();
    }
  }
  return q.trim();
}

function _parseMcqOptions(question) {
  const q = String(question || '');
  const patterns = [
    // (a) ... (b) ... or (1) ... (2) ...
    /(?<!Assertion\s)(?<!Reason\s)\(([a-d1-4])\)\s*(?!:)([\s\S]+?)(?=(?<!Assertion\s)(?<!Reason\s)\([a-d1-4]\)\s*(?!:)|$)/gi,
    // a) ... b) ... or 1) ... 2) ...
    /(?:^|\n|\s)([a-d1-4])\)\s+([\s\S]+?)(?=(?:\n|\s)[a-d1-4]\)\s+|$)/gi,
    // A. ... B. ... (line-start or preceded by newline)
    /(?:^|\n)\s*([A-D])\.\s+([\s\S]+?)(?=\n\s*[A-D]\.\s+|$)/g,
  ];
  for (const pat of patterns) {
    const opts = [];
    let m;
    while ((m = pat.exec(q)) !== null) {
      const txt = m[2].replace(/\s+/g, ' ').trim();
      if (txt) opts.push([m[1].toLowerCase(), txt]);
    }
    if (opts.length >= 2) return opts;
  }
  return [];
}

async function hybridRetrieve(pool, { question, subjectId = null, classId = null, chapterId = null, includeUnpublished = false, limit = 6 }) {
  const searchStem = _stripMcqOptionsForSearch(question);
  const params = [searchStem];
  let where = `c.is_active = TRUE AND ks.is_deleted = FALSE`;
  if (!includeUnpublished) {
    where += ` AND ks.is_published = TRUE`;
  }
  if (subjectId) {
    params.push(subjectId);
    where += ` AND c.subject_id = $${params.length}`;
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
  const stopWords = new Set([
    'what', 'is', 'are', 'the', 'of', 'in', 'a', 'an', 'to', 'and', 'for', 'how', 'why',
    'explain', 'define', 'tell', 'me', 'about', 'with', 'which', 'following', 'correct',
    'incorrect', 'statement', 'statements', 'option', 'options', 'choose', 'select', 'not',
    'each', 'every', 'some', 'many', 'such', 'only', 'also', 'into', 'from', 'that', 'this',
    'these', 'those', 'have', 'has', 'had', 'does', 'will', 'would', 'could', 'should',
  ]);
  const keywords = searchStem
    .toLowerCase()
    .replace(/[^a-z0-9\s]/g, ' ')
    .split(/\s+/)
    .filter((w) => w.length >= 3 && !stopWords.has(w))
    .slice(0, 8);

  const ftsRes = await pool.query(
    `SELECT c.id as chunk_id, c.source_id, c.subject_id, c.chapter_id,
            subj.name as subject_name, ch.name as chapter_name,
            ks.title as source_title, ks.source_type,
            c.content_type, c.text_content, c.page_number, c.timestamp_start,
            ts_rank(c.tsv, plainto_tsquery('english', $1)) as fts_score
     FROM naai_content_chunks c
     JOIN naai_knowledge_sources ks ON ks.id = c.source_id
     LEFT JOIN naai_subjects subj ON subj.id = c.subject_id
     LEFT JOIN naai_chapters ch ON ch.id = c.chapter_id
     WHERE ${where}
       AND c.tsv @@ plainto_tsquery('english', $1)
     ORDER BY fts_score DESC
     LIMIT ${limit * 2}`,
    params
  );

  let rows = ftsRes.rows;

  // Fallback keyword search if FTS returned < 3 chunks
  if (rows.length < 3 && keywords.length > 0) {
    const kwParams = [];
    let whereKw = `c.is_active = TRUE AND ks.is_deleted = FALSE`;
    if (!includeUnpublished) whereKw += ` AND ks.is_published = TRUE`;
    if (subjectId) {
      kwParams.push(subjectId);
      whereKw += ` AND c.subject_id = $${kwParams.length}`;
    }
    if (classId) {
      kwParams.push(classId);
      whereKw += ` AND c.class_id = $${kwParams.length}`;
    }
    if (chapterId) {
      kwParams.push(chapterId);
      whereKw += ` AND c.chapter_id = $${kwParams.length}`;
    }
    const kwConds = keywords.map((kw) => {
      kwParams.push(`%${kw}%`);
      return `c.text_content ILIKE $${kwParams.length}`;
    });
    const kwScoreExpr = kwConds.map((cond) => `(CASE WHEN ${cond} THEN 1 ELSE 0 END)`).join(' + ');
    const kwRes = await pool.query(
      `SELECT c.id as chunk_id, c.source_id, c.subject_id, c.chapter_id,
              subj.name as subject_name, ch.name as chapter_name,
              ks.title as source_title, ks.source_type,
              c.content_type, c.text_content, c.page_number, c.timestamp_start,
              0.25 as fts_score,
              (${kwScoreExpr}) as kw_hits
       FROM naai_content_chunks c
       JOIN naai_knowledge_sources ks ON ks.id = c.source_id
       LEFT JOIN naai_subjects subj ON subj.id = c.subject_id
       LEFT JOIN naai_chapters ch ON ch.id = c.chapter_id
       WHERE ${whereKw} AND (${kwConds.join(' OR ')})
       ORDER BY kw_hits DESC, c.id ASC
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

const STOP_STEM_WORDS = new Set([
  'which', 'what', 'when', 'where', 'whom', 'whose', 'that', 'this', 'these',
  'those', 'following', 'statement', 'statements', 'correct', 'incorrect',
  'choose', 'select', 'option', 'options', 'given', 'below', 'about',
  'among', 'respect', 'regarding', 'with', 'from', 'into', 'their', 'there',
  'have', 'been', 'being', 'does', 'true', 'false', 'both', 'none', 'only',
  'aspects', 'aspect', 'many', 'like', 'take', 'criterion',
]);

const NEGATION_PATTERN = /\b(no|not|never|cannot|can't|neither|nor|none|without)\b/i;

function _isPracticeTitle(title) {
  const t = String(title || '').toLowerCase();
  return ['practice', 'pyq', 'test', 'sheet', 'question', 'mcq'].some((k) => t.includes(k));
}

function _contentWords(text) {
  const words = new Set();
  const matches = String(text || '').match(/[a-zA-Z]{4,}/g) || [];
  for (const raw of matches) {
    let w = raw.toLowerCase();
    if (STOP_STEM_WORDS.has(w)) continue;
    if (w.length >= 5 && w.endsWith('s') && !w.endsWith('ss') && !w.endsWith('us') && !w.endsWith('is')) {
      w = w.slice(0, -1);
    }
    words.add(w);
  }
  return words;
}

function _splitSentencesSimple(text) {
  let clean = String(text || '')
    .replace(/www\.allen\.in|\[\s*\d+\s*\]|\ballen\b|NEET\s*:\s*Biology/gi, ' ')
    .replace(/file:\/\/\/[^\s]+|\b\d{1,2}\/\d{1,2}\/\d{2,4},\s*\d{1,2}:\d{2}\s*(?:AM|PM)?/g, ' ')
    .replace(/\n+(?=[•●▪]|\([A-F0-9]+\)\s+|\d{1,3}\.\s+|Q\d+[:.])/g, '\n')
    .replace(/(?<![.!?:•])\n+(?=[a-z(])/g, ' ');

  const parts = [];
  for (const rawBlock of clean.split(/\n+|[•●▪]/)) {
    const block = rawBlock.replace(/\s+/g, ' ').trim();
    if (!block || block.length < 25) continue;
    if (/^[\d\s|]+$/.test(block)) continue;
    for (let s of block.split(/(?<=[.!?])\s+/)) {
      s = s.trim();
      if (s.length < 25) continue;
      if (/^(?:Q\d+:|ANSWER KEY|[1-4]\)|[a-d]\)|\([a-d1-4]\))/i.test(s)) continue;
      if (/\b[1-4]\)\s+/.test(s) && !s.toLowerCase().startsWith('reason:')) continue;
      s = s.replace(/\s+[a-zA-Z]$/, '').trim();
      parts.push(s);
    }
  }
  return parts;
}

function _isMcqNoise(sentence) {
  const lower = String(sentence || '').toLowerCase();
  const noisePhrases = [
    'which of the following', 'mark the correct', 'all of them',
    'none of these', 'options represents', 'match the following',
    'select the correct', 'a - ', 'b - ', 'c - ',
  ];
  if (noisePhrases.some((p) => lower.includes(p))) return true;
  if (/\(\d\)|^\d+\)|\b[1-4]\)|\[neet|___+/.test(lower)) return true;
  if (lower.includes('?') && lower.split(/\s+/).length < 18) return true;
  return false;
}

function _splitCleanSentences(text) {
  let cleaned = String(text || '')
    .replace(/www\.allen\.in|NEET\s*:\s*Biology|The Living World\s*\[\s*\d+\s*\]/gi, ' ')
    .replace(/Reprint\s*\d{4}-\d{2}/gi, ' ')
    .replace(/\[\s*\d+\s*\]/g, ' ')
    .replace(/[\uf000-\uf8ff▯■●▪|→]+/g, ' ')
    .replace(/NCERT\s*Question\s*:.*?(?=\.|$)/gi, ' ')
    .replace(/(?<!\n)\n(?!\n)/g, ' ')
    .replace(/•/g, '. ')
    .replace(/(\b\d+\.\d+\s+[A-Z][A-Z\s]{4,35})(?=\s+[A-Z][a-z])/g, '$1: ');

  const raw = cleaned.split(/(?<=[.!?])\s+|\n{2,}/);
  const out = [];
  for (let s of raw) {
    s = s.replace(/\b(i{1,3}|iv|v|vi)\.\s*/gi, '').replace(/\s+/g, ' ').replace(/^[ .\-\t:]+|[ .\-\t:]+$/g, '');
    const low = s.toLowerCase();
    if ((low.startsWith('categories ') || low.startsWith('classification of ')) && s.split(' ').length > 12) {
      continue;
    }
    if (s.length >= 35 && /^[a-zA-Z0-9]/.test(s)) {
      if (!/[.!?]$/.test(s)) s += '.';
      out.push(s);
    }
  }
  return out;
}

async function _loadSubjectCorpus(pool, { subjectId = null, classId = null, chapterId = null, includeUnpublished = false }) {
  const params = [];
  let where = `c.is_active = TRUE AND ks.is_deleted = FALSE`;
  if (!includeUnpublished) where += ` AND ks.is_published = TRUE`;
  if (subjectId) {
    params.push(subjectId);
    where += ` AND c.subject_id = $${params.length}`;
  }
  if (classId) {
    params.push(classId);
    where += ` AND c.class_id = $${params.length}`;
  }
  if (chapterId) {
    params.push(chapterId);
    where += ` AND c.chapter_id = $${params.length}`;
  }
  const res = await pool.query(
    `SELECT c.id as chunk_id, c.source_id, ks.title as source_title, ks.source_type,
            c.page_number, c.timestamp_start, c.text_content
     FROM naai_content_chunks c
     JOIN naai_knowledge_sources ks ON ks.id = c.source_id
     WHERE ${where}
     ORDER BY c.source_id ASC, c.id ASC`,
    params
  );
  return res.rows.filter((r) => (r.text_content || '').trim().length > 0);
}

function _mapKeyToStudentOption(keyVal, mcqOpts) {
  if (!mcqOpts || mcqOpts.length === 0) return keyVal;
  const mOpt = keyVal.trim().match(/^\(?([a-d1-4])\)?$/i);
  if (mOpt) {
    const code = mOpt[1].toLowerCase();
    const idxMap = { a: 0, '1': 0, b: 1, '2': 1, c: 2, '3': 2, d: 3, '4': 3 };
    const idx = idxMap[code];
    if (idx !== undefined && idx < mcqOpts.length) {
      const [lbl, txt] = mcqOpts[idx];
      return `(${lbl}) ${txt.trim()}`;
    }
  }
  const keyLow = keyVal.trim().toLowerCase();
  const keyWords = _contentWords(keyVal);
  let bestOpt = null;
  let bestScore = 0;
  for (const [lbl, txt] of mcqOpts) {
    const txtClean = txt.trim();
    const txtLow = txtClean.toLowerCase();
    if (keyLow === txtLow || keyLow.includes(txtLow) || txtLow.includes(keyLow)) {
      return `(${lbl}) ${txtClean}`;
    }
    const optWords = _contentWords(txtClean);
    if (keyWords.size > 0 && optWords.size > 0) {
      let common = 0;
      for (const w of keyWords) if (optWords.has(w)) common++;
      const overlap = common / Math.max(keyWords.size, optWords.size);
      if (overlap > bestScore) {
        bestScore = overlap;
        bestOpt = `(${lbl}) ${txtClean}`;
      }
    }
  }
  return bestScore >= 0.5 && bestOpt ? bestOpt : keyVal;
}

function _lookupUploadedAnswerKey(stem, mcqOpts, corpus) {
  const stemWords = _contentWords(stem);
  if (stemWords.size < 3) return null;

  const bySource = new Map();
  for (const c of corpus) {
    if (!bySource.has(c.source_id)) bySource.set(c.source_id, []);
    bySource.get(c.source_id).push(c);
  }

  let bestMatch = null;
  for (const [, sChunks] of bySource) {
    if (!sChunks.length || !_isPracticeTitle(sChunks[0].source_title)) continue;
    for (const c of sChunks) {
      const qRegex = /(?:^|\n|\|\s*)(?:Q)?(\d{1,3})\s*[.)]\s+([^\n]{15,240}(?:\n[^\n]{10,200})?)/g;
      let m;
      while ((m = qRegex.exec(c.text_content)) !== null) {
        const qNum = m[1];
        const qLine = m[2];
        const endPos = Math.min(c.text_content.length, m.index + m[0].length + 140);
        const qWindow = `${qLine} ${c.text_content.slice(m.index + m[0].length, endPos)}`.trim();
        const qWords = _contentWords(qWindow);
        if (qWords.size === 0) continue;
        let common = 0;
        for (const w of stemWords) if (qWords.has(w)) common++;
        const overlap = common / stemWords.size;
        if (overlap >= 0.65 && (!bestMatch || overlap > bestMatch.overlap)) {
          bestMatch = { overlap, chunk: c, qNum };
        }
      }
    }
  }

  if (!bestMatch) return null;
  const fullText = bySource.get(bestMatch.chunk.source_id).map((x) => x.text_content).join('\n');
  let keyVal = null;
  const escNum = bestMatch.qNum.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const m1 = fullText.match(new RegExp(`(?:^|\\n)\\s*Q${escNum}\\s*[:.\\-]\\s*([^\\n]+)`, 'i'));
  if (m1) keyVal = m1[1].trim();
  else {
    const akIdx = fullText.toLowerCase().indexOf('answer key');
    if (akIdx !== -1) {
      const akText = fullText.slice(akIdx);
      const m2 = akText.match(new RegExp(`(?:^|\\n|\\s)${escNum}\\s*[.\\)]\\s*\\(?([a-d1-4])\\)?`, 'i'));
      if (m2) keyVal = `(${m2[1].toLowerCase()})`;
    }
  }
  if (!keyVal) return null;
  const mapped = _mapKeyToStudentOption(keyVal, mcqOpts);
  const cleanTitle = bestMatch.chunk.source_title.replace(/\ballen\b/gi, 'Academy');
  return {
    answer_prefix: `Correct Answer: ${mapped} (confirmed from ${cleanTitle} Answer Key). `,
    supporting_sentence: null,
    option_breakdown: null,
  };
}

function _evaluateStatementAgainstCorpus(stmt, corpus) {
  const stmtLow = String(stmt || '').toLowerCase();
  const stmtWords = _contentWords(stmt);
  if (stmtWords.size < 2) return { isOk: null, score: 0, sent: null };

  const stmtHasNeg = NEGATION_PATTERN.test(stmtLow);
  let bestScore = 0;
  let bestSent = null;

  for (const c of corpus) {
    for (const sent of _splitSentencesSimple(c.text_content)) {
      const sWords = _contentWords(sent);
      let overlap = 0;
      for (const w of stmtWords) if (sWords.has(w)) overlap++;
      if (overlap < 2) continue;
      let sc = overlap / stmtWords.size;
      if (!_isPracticeTitle(c.source_title)) sc += 0.05;
      if (sc > bestScore) {
        bestScore = sc;
        bestSent = sent;
      }
    }
  }

  if (bestScore < 0.30 || !bestSent) return { isOk: null, score: bestScore, sent: null };
  const sentLow = bestSent.toLowerCase();
  const sentHasNeg = NEGATION_PATTERN.test(sentLow);

  if (stmtLow.includes('living') && (sentLow.includes('neither living nor non-living') || sentLow.includes('not living'))) {
    if (!stmtHasNeg) return { isOk: false, score: bestScore, sent: bestSent };
  }
  return { isOk: stmtHasNeg === sentHasNeg, score: bestScore, sent: bestSent };
}

function _verifyAssertionReason(question, mcqOpts, corpus) {
  const mA = question.match(/Assertion\s*(?:\(A\))?\s*:\s*([\s\S]+?)(?=Reason\s*(?:\(R\))?\s*:)/i);
  const mR = question.match(/Reason\s*(?:\(R\))?\s*:\s*([\s\S]+?)(?=(?<!Assertion\s)(?<!Reason\s)\([a-d1-4]\)\s+|$)/i);
  if (!mA || !mR) return null;

  const aRes = _evaluateStatementAgainstCorpus(mA[1], corpus);
  const rRes = _evaluateStatementAgainstCorpus(mR[1], corpus);
  if (aRes.isOk === null || rRes.isOk === null) return null;

  let targetOpt = null;
  for (const [lbl, txt] of mcqOpts) {
    const t = txt.toLowerCase();
    if (aRes.isOk && rRes.isOk && t.includes('both') && t.includes('true') && (t.includes('correct explanation') || t.includes('explains')) && !t.includes('not')) {
      targetOpt = `(${lbl}) ${txt.trim()}`;
      break;
    }
    if (aRes.isOk && !rRes.isOk && (t.includes('a is true') || t.includes('assertion is true')) && (t.includes('r is false') || t.includes('reason is false'))) {
      targetOpt = `(${lbl}) ${txt.trim()}`;
      break;
    }
    if (!aRes.isOk && rRes.isOk && (t.includes('a is false') || t.includes('assertion is false')) && (t.includes('r is true') || t.includes('reason is true'))) {
      targetOpt = `(${lbl}) ${txt.trim()}`;
      break;
    }
    if (!aRes.isOk && !rRes.isOk && t.includes('both') && t.includes('false')) {
      targetOpt = `(${lbl}) ${txt.trim()}`;
      break;
    }
  }
  if (!targetOpt) return null;
  return {
    answer_prefix: `Correct Answer: ${targetOpt}. `,
    supporting_sentence: rRes.sent || aRes.sent,
    option_breakdown: [
      `Assertion (A) is ${aRes.isOk ? 'True' : 'False'}: ${aRes.sent || 'Checked against academy material.'}`,
      `Reason (R) is ${rRes.isOk ? 'True' : 'False'}: ${rRes.sent || 'Checked against academy material.'}`,
    ],
  };
}

function _verifyStatementPair(question, mcqOpts, corpus) {
  const m = question.match(/Statement\s*(?:I|1|A)\s*:\s*([\s\S]+?)Statement\s*(?:II|2|B)\s*:\s*([\s\S]+?)(?=(?<!Statement\s)\([a-d1-4]\)\s+|$)/i);
  if (!m) return null;
  const s1 = _evaluateStatementAgainstCorpus(m[1], corpus);
  const s2 = _evaluateStatementAgainstCorpus(m[2], corpus);
  if (s1.isOk === null || s2.isOk === null) return null;

  let targetOpt = null;
  for (const [lbl, txt] of mcqOpts) {
    const t = txt.toLowerCase();
    if (s1.isOk && s2.isOk && t.includes('both') && (t.includes('correct') || t.includes('true')) && !t.includes('incorrect')) {
      targetOpt = `(${lbl}) ${txt.trim()}`;
      break;
    }
    if (!s1.isOk && !s2.isOk && t.includes('both') && (t.includes('incorrect') || t.includes('false'))) {
      targetOpt = `(${lbl}) ${txt.trim()}`;
      break;
    }
    if (s1.isOk && !s2.isOk && (t.includes('i is correct') || t.includes('a is correct') || t.includes('1 is correct')) && (t.includes('ii is incorrect') || t.includes('b is incorrect') || t.includes('2 is incorrect'))) {
      targetOpt = `(${lbl}) ${txt.trim()}`;
      break;
    }
    if (!s1.isOk && s2.isOk && (t.includes('i is incorrect') || t.includes('a is incorrect') || t.includes('1 is incorrect')) && (t.includes('ii is correct') || t.includes('b is correct') || t.includes('2 is correct'))) {
      targetOpt = `(${lbl}) ${txt.trim()}`;
      break;
    }
  }
  if (!targetOpt) return null;
  return {
    answer_prefix: `Correct Answer: ${targetOpt}. `,
    supporting_sentence: s1.sent || s2.sent,
    option_breakdown: [
      `Statement I is ${s1.isOk ? 'Correct' : 'Incorrect'}: ${s1.sent || 'Checked against academy material.'}`,
      `Statement II is ${s2.isOk ? 'Correct' : 'Incorrect'}: ${s2.sent || 'Checked against academy material.'}`,
    ],
  };
}

function _verifyStatementMcq(stemLow, mcqOpts, corpus) {
  const avgWords = mcqOpts.reduce((acc, [, t]) => acc + t.trim().split(/\s+/).length, 0) / Math.max(1, mcqOpts.length);
  if (avgWords < 5) return null;

  const wantsIncorrect = ['incorrect', 'not correct', 'not true', 'false', 'wrong', 'except'].some((k) => stemLow.includes(k));
  const evals = mcqOpts.map(([lbl, txt]) => {
    const cleanTxt = txt.replace(/\s+/g, ' ').trim();
    const res = _evaluateStatementAgainstCorpus(cleanTxt, corpus);
    return { lbl, cleanTxt, ...res };
  });

  const breakdown = evals.map((e) => {
    const status = e.isOk === true ? 'Correct' : e.isOk === false ? 'Incorrect' : 'Not explicitly contradicted';
    return `(${e.lbl}) ${status}: ${e.sent || 'No contradicting evidence in academy material.'}`;
  });

  if (wantsIncorrect) {
    const contradicted = evals.filter((e) => e.isOk === false).sort((a, b) => b.score - a.score);
    if (contradicted.length >= 1) {
      const top = contradicted[0];
      return {
        answer_prefix: `Correct Answer: (${top.lbl}) ${top.cleanTxt} `,
        supporting_sentence: top.sent,
        option_breakdown: breakdown,
      };
    }
  } else {
    const supported = evals.filter((e) => e.isOk === true).sort((a, b) => b.score - a.score);
    if (supported.length >= 1) {
      const top = supported[0];
      return {
        answer_prefix: `Correct Answer: (${top.lbl}) ${top.cleanTxt} `,
        supporting_sentence: top.sent,
        option_breakdown: breakdown,
      };
    }
  }
  return null;
}

function _verifyDefiningPropertyMcq(stemLow, mcqOpts, corpus) {
  if (!['un-exceptionally', 'unexceptionally', 'without exception', 'defining', 'exclusive', 'distinguished'].some((k) => stemLow.includes(k))) {
    return null;
  }
  const allSents = [];
  for (const c of corpus) allSents.push(..._splitSentencesSimple(c.text_content));

  const definingCues = ['defining property', 'defining feature', 'most obvious and technically complicated', 'response to stimuli', 'respond to these environmental stimuli', 'consciousness'];
  const exceptionCues = ['cannot be taken as a defining', 'not a defining', 'all-inclusive defining', 'do not reproduce', 'non-living objects also grow', 'neither living nor non-living', 'not living things'];
  const synonyms = {
    responsiveness: ['respond', 'response', 'stimuli', 'consciousness', 'sense'],
    responsive: ['respond', 'response', 'stimuli', 'consciousness'],
    touch: ['stimuli', 'sense', 'response', 'consciousness'],
    reproduction: ['reproduce', 'reproducing'],
    growth: ['grow', 'increase in mass'],
    metabolism: ['metabolic'],
    cellular: ['cell', 'cells'],
    evolution: ['evolving'],
  };

  const scored = [];
  mcqOpts.forEach(([lbl, txt], optIdx) => {
    const cleanTxt = txt.replace(/\s+/g, ' ').trim();
    const optLow = cleanTxt.toLowerCase();
    if (optLow.includes('all of these') || optLow.includes('all of the above')) return;
    const baseTerms = (optLow.match(/[a-zA-Z]{4,}/g) || []).filter((w) => !STOP_STEM_WORDS.has(w));
    const expanded = [...baseTerms];
    for (const w of baseTerms) {
      for (const [k, vals] of Object.entries(synonyms)) {
        if (k.includes(w) || w.includes(k)) expanded.push(...vals);
      }
    }
    const terms = [...new Set(expanded)];
    if (terms.length === 0) return;

    let posHits = 0;
    let negHits = 0;
    let bestPosSent = '';
    let bestNegSent = '';
    let bestAnySent = '';
    for (const s of allSents) {
      const sl = s.toLowerCase();
      if (!terms.some((t) => sl.includes(t))) continue;
      if (!bestAnySent && baseTerms.some((bt) => sl.includes(bt))) bestAnySent = s;
      if (exceptionCues.some((ec) => sl.includes(ec))) {
        negHits++;
        if (!bestNegSent) bestNegSent = s;
      } else if (definingCues.some((dc) => sl.includes(dc))) {
        posHits++;
        if (!bestPosSent) bestPosSent = s;
      }
    }
    let netScore = posHits * 2.0 - negHits * 2.5;
    if (optLow.includes('respons') || optLow.includes('consciousness')) netScore += 1.0;
    const reason = bestPosSent || bestNegSent || bestAnySent || 'No exclusive/defining-property evidence in academy material.';
    scored.push({ netScore, optIdx, lbl, cleanTxt, reason });
  });

  if (scored.length === 0) return null;
  const wantsNegative = ['is not', 'are not', 'not a ', 'not an ', 'not correct', 'not true', 'incorrect', 'except', 'false', 'wrong']
    .some((k) => stemLow.includes(k));

  if (wantsNegative) {
    const byNeg = [...scored].sort((a, b) => a.netScore - b.netScore);
    if (byNeg.length >= 2 && byNeg[0].netScore < byNeg[1].netScore) {
      const worst = byNeg[0];
      const breakdown = [...scored]
        .sort((a, b) => a.optIdx - b.optIdx)
        .map((s) => `(${s.lbl}) ${s.netScore === worst.netScore ? 'Not defining / Has exceptions' : 'Defining / Accepted'}: ${s.reason}`);
      return {
        answer_prefix: `Correct Answer: (${worst.lbl}) ${worst.cleanTxt}. `,
        supporting_sentence: worst.reason,
        option_breakdown: breakdown,
      };
    }
    return null;
  }

  const byScore = [...scored].sort((a, b) => b.netScore - a.netScore);
  if (byScore.length >= 2 && byScore[0].netScore > byScore[1].netScore && byScore[0].netScore > 0) {
    const best = byScore[0];
    const breakdown = [...scored]
      .sort((a, b) => a.optIdx - b.optIdx)
      .map((s) => `(${s.lbl}) ${s.netScore === best.netScore ? 'Defining / No exception' : 'Not exclusive / Has exceptions'}: ${s.reason}`);
    return {
      answer_prefix: `Correct Answer: (${best.lbl}) ${best.cleanTxt}. `,
      supporting_sentence: best.reason,
      option_breakdown: breakdown,
    };
  }
  return null;
}

function _verifyMatchTheFollowing(question, mcqOpts, corpus) {
  const qLow = question.toLowerCase();
  if (!qLow.includes('match') && !qLow.includes('column')) return null;

  // Extract Column I items like "A. Mango" or "(A) Mango" or "1. Mango" and Column II items like "(i) Poaceae" or "i. Poaceae"
  const stem = _stripMcqOptionsForSearch(question);
  const leftItems = {};
  const rightItems = {};
  const leftMatches = [...stem.matchAll(/(?:^|\n|\s)(?:([A-D])\s*[.)]|(?:\(([A-D])\)))\s*([A-Za-z][^;\n]{2,40}?)(?=(?:\s+[A-D]\s*[.)]|\s+\([A-D]\)|\s+[i1-4]+\s*[.)]|\s+\([i1-4]+\)|Column|\n|$))/gi)];
  for (const m of leftMatches) {
    const key = (m[1] || m[2]).toUpperCase();
    const val = m[3].trim();
    if (val && !leftItems[key]) leftItems[key] = val;
  }
  const rightMatches = [...stem.matchAll(/(?:^|\n|\s)(?:\(([iIvV1-4]+)\)|([iIvV1-4]+)\s*[.)])\s*([A-Za-z][^;\n]{2,45}?)(?=(?:\s+\([iIvV1-4]+\)|\s+[iIvV1-4]+\s*[.)]|\n|$))/g)];
  for (const m of rightMatches) {
    const key = (m[1] || m[2]).toLowerCase();
    const val = m[3].trim();
    if (val && !rightItems[key]) rightItems[key] = val;
  }

  if (Object.keys(leftItems).length < 2 || Object.keys(rightItems).length < 2) return null;

  const allText = corpus.map((c) => c.text_content).join('\n').toLowerCase();
  const sents = [];
  for (const c of corpus) sents.push(..._splitSentencesSimple(c.text_content));

  const pairScore = (lVal, rVal) => {
    const lw = [..._contentWords(lVal)];
    const rw = [..._contentWords(rVal)];
    if (lw.length === 0 || rw.length === 0) return 0;
    let best = 0;
    for (const s of sents) {
      const sl = s.toLowerCase();
      if (lw.some((w) => sl.includes(w)) && rw.some((w) => sl.includes(w))) {
        best += 2;
      }
    }
    if (best === 0) {
      // Check proximity in chunk text
      const idx = allText.indexOf(lw[0]);
      if (idx !== -1) {
        const win = allText.slice(Math.max(0, idx - 120), idx + 180);
        if (rw.some((w) => win.includes(w))) best += 1;
      }
    }
    return best;
  };

  let bestOpt = null;
  let bestTotal = -1;
  let secondBest = -1;
  for (const [lbl, txt] of mcqOpts) {
    const pairs = [...txt.matchAll(/([A-D])\s*[-–:]\s*\(?([iIvV1-4]+)\)?/gi)];
    if (pairs.length < 2) continue;
    let total = 0;
    for (const p of pairs) {
      const lKey = p[1].toUpperCase();
      const rKey = p[2].toLowerCase();
      if (leftItems[lKey] && rightItems[rKey]) {
        total += pairScore(leftItems[lKey], rightItems[rKey]);
      }
    }
    if (total > bestTotal) {
      secondBest = bestTotal;
      bestTotal = total;
      bestOpt = `(${lbl}) ${txt.trim()}`;
    } else if (total > secondBest) {
      secondBest = total;
    }
  }

  if (bestOpt && bestTotal > 0 && bestTotal > secondBest) {
    return {
      answer_prefix: `Correct Answer: ${bestOpt}. `,
      supporting_sentence: `Matched Column I (${Object.entries(leftItems).map(([k, v]) => `${k}: ${v}`).join(', ')}) against the grounded academy material.`,
      option_breakdown: null,
    };
  }
  return null;
}

function _verifyNegativeShortMcq(stem, mcqOpts, corpus) {
  const stemLow = stem.toLowerCase();
  const isNeg = ['is not', 'are not', 'do not', 'does not', 'not a ', 'not an ', 'not correct', 'not true', 'incorrect', 'except', 'false', 'wrong']
    .some((k) => stemLow.includes(k));
  if (!isNeg) return null;

  const pureTheory = corpus.filter((c) => !_isPracticeTitle(c.source_title));
  const searchPools = pureTheory.length > 0 && pureTheory.length < corpus.length ? [pureTheory, corpus] : [corpus];
  const stemWords = _contentWords(stem);

  for (const poolChunks of searchPools) {
    const allSents = [];
    for (const c of poolChunks) {
      for (const s of _splitSentencesSimple(c.text_content)) {
        allSents.push({ s, c });
      }
    }

    // 1. Direct negation / exception match on an option
    const exceptionCues = ['cannot be taken', 'not a defining', 'do not ', 'does not ', 'not ', 'never ', 'except ', 'sterile', 'non-living also'];
    const scoredNeg = [];
    for (const [lbl, txt] of mcqOpts) {
      const cleanTxt = txt.trim();
      const optLow = cleanTxt.toLowerCase();
      if (optLow.includes('all of these') || optLow.includes('none of these')) continue;
      const optWords = (optLow.match(/[a-zA-Z]{4,}/g) || []);
      if (optWords.length === 0) continue;

      let negSent = null;
      let negScore = 0;
      for (const { s } of allSents) {
        const sl = s.toLowerCase();
        if (!optWords.some((w) => sl.includes(w))) continue;
        const stemHits = [...stemWords].filter((w) => sl.includes(w)).length;
        const hasNeg = exceptionCues.some((ec) => sl.includes(ec));
        if (hasNeg && stemHits >= 1) {
          const sc = stemHits + (sl.includes(optLow) ? 2 : 1);
          if (sc > negScore) {
            negScore = sc;
            negSent = s;
          }
        }
      }
      if (negSent) {
        scoredNeg.push({ lbl, cleanTxt, negScore, negSent });
      }
    }

    scoredNeg.sort((a, b) => b.negScore - a.negScore);
    if (scoredNeg.length === 1 || (scoredNeg.length >= 2 && scoredNeg[0].negScore > scoredNeg[1].negScore)) {
      const top = scoredNeg[0];
      return {
        answer_prefix: `Correct Answer: (${top.lbl}) ${top.cleanTxt}. `,
        supporting_sentence: top.negSent,
        option_breakdown: null,
      };
    }

    // 2. Odd-one-out: if 3 options are supported by the top stem-matching sentence/window and 1 is NOT
    const ranked = [];
    for (const { s, c } of allSents) {
      const sWords = _contentWords(s);
      let overlap = 0;
      for (const w of stemWords) if (sWords.has(w)) overlap++;
      if (overlap >= 1) ranked.push({ score: overlap / Math.max(1, stemWords.size), s, c });
    }
    ranked.sort((a, b) => b.score - a.score);
    if (ranked.length > 0) {
      const top = ranked[0];
      const blob = top.s.toLowerCase();
      const supported = [];
      const unsupported = [];
      for (const [lbl, txt] of mcqOpts) {
        const cleanTxt = txt.trim();
        const optLow = cleanTxt.toLowerCase();
        if (optLow.includes('all of these') || optLow.includes('none of these')) continue;
        const optWords = (optLow.match(/[a-zA-Z]{4,}/g) || []);
        if (optWords.length === 0) continue;
        if (optWords.some((w) => blob.includes(w))) supported.push(`(${lbl}) ${cleanTxt}`);
        else unsupported.push(`(${lbl}) ${cleanTxt}`);
      }
      if (supported.length >= 2 && unsupported.length === 1) {
        return {
          answer_prefix: `Correct Answer: ${unsupported[0]}. `,
          supporting_sentence: top.s,
          option_breakdown: null,
        };
      }
    }
  }
  return null;
}

function _verifyMcqFromAllSources(question, stem, mcqOpts, corpus) {
  if (!corpus || corpus.length === 0 || !mcqOpts || mcqOpts.length < 2) return null;

  const akRes = _lookupUploadedAnswerKey(stem, mcqOpts, corpus);
  if (akRes) return akRes;

  const qLow = question.toLowerCase();
  if (qLow.includes('assertion') && qLow.includes('reason')) {
    return _verifyAssertionReason(question, mcqOpts, corpus);
  }
  if (qLow.includes('statement') && (qLow.includes('statement ii') || qLow.includes('statement b') || qLow.includes('statement 2'))) {
    return _verifyStatementPair(question, mcqOpts, corpus);
  }

  const matchRes = _verifyMatchTheFollowing(question, mcqOpts, corpus);
  if (matchRes) return matchRes;

  const stemLow = stem.toLowerCase();
  const defRes = _verifyDefiningPropertyMcq(stemLow, mcqOpts, corpus);
  if (defRes) return defRes;

  const stmtRes = _verifyStatementMcq(stemLow, mcqOpts, corpus);
  if (stmtRes) return stmtRes;

  const isNegativeMcq = ['is not', 'are not', 'not a ', 'not an ', 'not correct', 'not true', 'incorrect', 'except', 'false', 'wrong']
    .some((k) => stemLow.includes(k));
  if (isNegativeMcq) {
    return _verifyNegativeShortMcq(stem, mcqOpts, corpus);
  }

  // Scan theory chunks first; if no option matches, also scan full corpus (e.g. Reason/Explanation lines in practice sheets)
  const pureTheory = corpus.filter((c) => !_isPracticeTitle(c.source_title));
  const searchPools = pureTheory.length > 0 && pureTheory.length < corpus.length ? [pureTheory, corpus] : [corpus];
  const stemWords = _contentWords(stem);

  for (const poolChunks of searchPools) {
    const ranked = [];
    for (const c of poolChunks) {
      for (const sent of _splitSentencesSimple(c.text_content)) {
        const sWords = _contentWords(sent);
        let overlap = 0;
        for (const w of stemWords) if (sWords.has(w)) overlap++;
        if (overlap === 0) continue;
        const sLow = sent.toLowerCase();
        const defBonus = ['defining', 'exclusive', 'most obvious', 'therefore'].some((k) => sLow.includes(k)) ? 0.4 : 0;
        const ratioBonus = (overlap / Math.max(1, stemWords.size)) * 2.0;
        ranked.push({ score: overlap + ratioBonus + defBonus, overlap, sent, chunk: c });
      }
    }
    if (ranked.length === 0) continue;
    ranked.sort((a, b) => b.score - a.score);

    for (const candidate of ranked.slice(0, 5)) {
      if (candidate.overlap < Math.min(2, stemWords.size)) continue;
      const topSent = candidate.sent;
      const topChunk = candidate.chunk;
      const topSentLow = topSent.toLowerCase();

      const focusedParts = [topSentLow];
      const idx = topChunk.text_content.toLowerCase().indexOf(topSent.slice(0, 40).toLowerCase());
      if (idx !== -1) {
        const winStart = Math.max(0, idx - 40);
        const winEnd = Math.min(topChunk.text_content.length, idx + topSent.length + 40);
        focusedParts.push(topChunk.text_content.slice(winStart, winEnd).toLowerCase());
      }
      const focusedBlob = focusedParts.join(' ');

      let allOfTheseLabel = null;
      let noneOfTheseLabel = null;
      const scoredOpts = [];
      let sameSentenceHits = 0;

      for (const [optLbl, optTxt] of mcqOpts) {
        const optClean = optTxt.trim();
        const optLow = optClean.toLowerCase();
        if (optLow.includes('all of these') || optLow.includes('all of the above')) {
          allOfTheseLabel = `(${optLbl}) ${optClean}`;
          continue;
        }
        if (optLow.includes('none of these') || optLow.includes('none of the above')) {
          noneOfTheseLabel = `(${optLbl}) ${optClean}`;
          continue;
        }
        const optWords = (optClean.match(/[a-zA-Z]{4,}/g) || []).map((w) => w.toLowerCase());
        if (optWords.length === 0) continue;
        if (optWords.some((w) => topSentLow.includes(w))) sameSentenceHits++;
        const hits = optWords.filter((w) => focusedBlob.includes(w)).length;
        if (hits === 0) continue;
        let sc = (hits / optWords.length) * 2.0;
        if (focusedBlob.includes(optLow)) sc += 2.0;
        scoredOpts.push({ sc, label: `(${optLbl}) ${optClean}` });
      }

      scoredOpts.sort((a, b) => b.sc - a.sc);
      if (allOfTheseLabel && sameSentenceHits >= 2) {
        const matchedLabels = scoredOpts.map((o) => o.label);
        return {
          answer_prefix: `Correct Answer: ${allOfTheseLabel} — ${matchedLabels.join(', ')} are supported by the academy material. `,
          supporting_sentence: topSent,
          option_breakdown: null,
        };
      }
      if (scoredOpts.length === 1 && scoredOpts[0].sc >= 1.8) {
        return {
          answer_prefix: `Correct Answer: ${scoredOpts[0].label}. `,
          supporting_sentence: topSent,
          option_breakdown: null,
        };
      }
      if (scoredOpts.length >= 2 && scoredOpts[0].sc >= 1.5 && scoredOpts[0].sc >= scoredOpts[1].sc + 0.4) {
        return {
          answer_prefix: `Correct Answer: ${scoredOpts[0].label}. `,
          supporting_sentence: topSent,
          option_breakdown: null,
        };
      }
      if (noneOfTheseLabel && scoredOpts.length === 0 && candidate === ranked[0]) {
        // Only fall through to check other candidates first
      }
    }
  }

  // Also try negative/do-not-reproduce fallback if positive match found nothing
  return _verifyNegativeShortMcq(stem, mcqOpts, corpus);
}

async function _verifyMcqWithGroundedLLM(question, chunks) {
  const apiKey = (process.env.OPENAI_API_KEY || process.env.CHATGPT_API_KEY || '').trim();
  if (!apiKey) return null;
  try {
    const OpenAI = require('openai');
    const client = new OpenAI({ apiKey });
    const contextText = chunks
      .slice(0, 5)
      .map((c, i) => `[Source ${i + 1}: ${c.source_title}]\n${(c.text_content || '').slice(0, 1200)}`)
      .join('\n\n');
    const resp = await client.chat.completions.create({
      model: 'gpt-4o-mini',
      temperature: 0,
      max_tokens: 300,
      response_format: { type: 'json_object' },
      messages: [
        {
          role: 'system',
          content:
            'You are NA AI, an expert NEET Biology, Chemistry & Physics tutor. Solve the MCQ accurately. Use the provided Academy/NCERT context if relevant. Return strict JSON: {"correct_option": "(c) exact option text", "explanation": "concise 1-2 sentence explanation of why that option is correct"}.',
        },
        {
          role: 'user',
          content: `Context:\n${contextText}\n\nQuestion:\n${question}`,
        },
      ],
    });
    const raw = resp.choices?.[0]?.message?.content || '';
    const parsed = JSON.parse(raw);
    if (parsed.correct_option && parsed.explanation) {
      return {
        answer_prefix: `Correct Answer: ${String(parsed.correct_option).trim()}. `,
        supporting_sentence: String(parsed.explanation).trim(),
        option_breakdown: null,
      };
    }
  } catch (err) {
    console.warn('[NAAI_LLM_MCQ_FALLBACK]', err.message);
  }
  return null;
}

const GROQ_API_KEY = (process.env.GROQ_API_KEY || '').trim();
const GROQ_MODEL = (process.env.GROQ_MODEL || 'openai/gpt-oss-120b').trim();
const GROQ_BASE_URL = (process.env.GROQ_BASE_URL || 'https://api.groq.com/openai/v1').trim();

const EDUCATIONAL_SYSTEM_PROMPT = `You are NA NEET Tutor — an active, 1-on-1 personal NEET AI tutor (like JeetAI) for Biology, Physics, and Chemistry at Indraprastha NEET Academy.
Instead of acting like a dry textbook or static chatbot, teach like a warm, sharp Indian NEET personal tutor sitting next to the student:
LANGUAGE RULE: ALWAYS write the entire response (titles, explanations, steps, equations, and TTS narration) strictly in clear, natural Indian English. Even if the student asks in Hindi or Hinglish, understand it accurately and answer ONLY in Indian English.
JEETAI TEACHING STYLE:
1. Question-first & Answer-clear: For MCQs, start the Answer block with "Correct Answer: (x) <option text>" and immediately explain the core reason in 1-2 crisp sentences.
2. Step-by-Step Teaching (numbered_steps): Always break down the solution or mechanism progressively in numbered steps:
   - Biology: break down the physiological/NCERT mechanism step by step AND briefly clarify why the wrong options are traps.
   - Chemistry (Physical): show Formula -> Given values -> Unit conversion -> Final calculation step by step (include an "equation" block for the formula/calculation).
   - Chemistry (Organic/Inorganic): show structure/IUPAC numbering/electron flow step by step (include an "equation" block when helpful).
   - Physics: show Principle -> Formula -> Substitution -> Final answer with units step by step.
3. NEET Exam Trap & Quick Check: End with a crisp "NEET Trap & Quick Check" block flagging the most common student mistake and a 1-line self-check question to test understanding.
4. For TTS "narration": write clean speakable Indian English without markdown, brackets, or Unicode math superscripts — e.g. write "Option B" instead of "(B)", "10 to the power 15" instead of "10¹⁵", "H plus" instead of "H⁺", "into" instead of "×".
5. Never contradict a VERIFIED ACADEMY ANSWER if provided. Do NOT mention 'Allen' or raw URLs/page footers.

Return ONLY valid JSON matching:
{
  "lesson_title": "Short clear whiteboard title",
  "answer_type": "conceptual | mcq | assertion_reason | numerical | comparison | followup",
  "blocks": [
    {"type": "heading", "content": "Title", "narration": ""},
    {"type": "definition", "title": "Answer & Core Concept", "content": "Direct answer and crisp core idea in 1-on-1 Indian English tutor tone", "narration": "Spoken Indian English explanation without markdown symbols"},
    {"type": "equation", "content": "Optional formula / chemical equation / calculation line", "narration": "Spoken formula or calculation"},
    {"type": "numbered_steps", "title": "Step-by-Step Breakdown", "items": ["Step 1: ...", "Step 2: ...", "Step 3: ..."], "narration": "Spoken step-by-step walkthrough"},
    {"type": "important_point", "title": "NEET Trap & Quick Check", "content": "Common exam trap + 1-line quick check question", "narration": "Spoken NEET trap and quick check"}
  ]
}
Keep 4-5 crisp blocks (omit the equation block when not needed, e.g., pure Biology).`;

async function _generateGroqLesson({
  question,
  mode,
  subjectName,
  chapterName,
  chunks,
  verifiedAnswer,
  recentMessages = [],
}) {
  if (!GROQ_API_KEY) return null;
  try {
    const contextPkg = (chunks || [])
      .slice(0, 5)
      .map((c) => {
        const cleanTitle = String(c.source_title || '').replace(/\ballen\b/gi, 'Academy');
        const loc = c.page_number
          ? `Page ${c.page_number}`
          : c.timestamp_start != null
            ? `Timestamp ${Math.floor(c.timestamp_start)}s`
            : 'Excerpt';
        const cleanText = String(c.text_content || '')
          .replace(/www\.allen\.in|\[\s*\d+\s*\]|\ballen\b/gi, ' ')
          .replace(/\s+/g, ' ')
          .trim()
          .slice(0, 650);
        return `[source_id=${c.source_id} | title="${cleanTitle}" | type=${c.source_type} | ${loc}]\n${cleanText}`;
      })
      .join('\n\n');

    const historyText = (recentMessages || [])
      .slice(-4)
      .map((m) => `${m.role === 'student' ? 'Student' : 'Tutor'}: ${String(m.content || '').slice(0, 220)}`)
      .join('\n');

    const userPrompt = [
      `Subject: ${subjectName} | Chapter: ${chapterName} | Mode: ${mode.toUpperCase()}`,
      historyText ? `Recent Conversation:\n${historyText}` : '',
      contextPkg ? `ACADEMY CONTEXT PACKAGE:\n${contextPkg}` : 'ACADEMY CONTEXT PACKAGE:\n(No specific excerpts matched; answer using accurate NEET NCERT/Chemistry/Physics/Biology principles.)',
      verifiedAnswer ? `VERIFIED ACADEMY ANSWER (MUST FOLLOW):\n${verifiedAnswer}` : '',
      `Student Question:\n${question}`,
    ]
      .filter(Boolean)
      .join('\n\n');

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 28000);
    const resp = await fetch(`${GROQ_BASE_URL}/chat/completions`, {
      method: 'POST',
      signal: controller.signal,
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${GROQ_API_KEY}`,
      },
      body: JSON.stringify({
        model: GROQ_MODEL,
        temperature: 0.2,
        max_tokens: 1800,
        response_format: { type: 'json_object' },
        messages: [
          { role: 'system', content: EDUCATIONAL_SYSTEM_PROMPT },
          { role: 'user', content: userPrompt },
        ],
      }),
    });
    clearTimeout(timer);

    if (!resp.ok) {
      const errTxt = await resp.text();
      console.warn('[NAAI_GROQ_HTTP_ERROR]', resp.status, errTxt.slice(0, 200));
      return null;
    }

    const data = await resp.json();
    let raw = data.choices?.[0]?.message?.content || '';
    raw = raw.trim().replace(/^```(?:json)?\s*/i, '').replace(/\s*```$/i, '').trim();
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed.blocks) || parsed.blocks.length === 0) return null;
    return parsed;
  } catch (err) {
    console.warn('[NAAI_GROQ_ERROR]', err.message);
    return null;
  }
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

async function generateGroundedLesson(pool, {
  question,
  mode = 'learn',
  subjectId = null,
  classId = null,
  chapterId = null,
  includeUnpublished = false,
  recentMessages = [],
}) {
  let subjectName = 'NEET Syllabus';
  if (subjectId) {
    const subjRes = await pool.query('SELECT name FROM naai_subjects WHERE id = $1', [subjectId]);
    if (subjRes.rows[0]?.name) subjectName = subjRes.rows[0].name;
  }
  let chapterName = 'All Chapters';
  if (chapterId) {
    const chRes = await pool.query('SELECT name FROM naai_chapters WHERE id = $1', [chapterId]);
    if (chRes.rows[0]?.name) chapterName = chRes.rows[0].name;
  }

  const effectiveQuery = _contextualizeQuery(question, recentMessages);
  let chunks = await hybridRetrieve(pool, {
    question: effectiveQuery,
    subjectId,
    classId,
    chapterId,
    includeUnpublished,
    limit: 6,
  });

  let effectiveChapterId = chapterId;
  // Cross-chapter fallback within the same subject if the selected chapter had 0 matching chunks
  if (chunks.length === 0 && chapterId) {
    chunks = await hybridRetrieve(pool, {
      question: effectiveQuery,
      subjectId,
      classId: null,
      chapterId: null,
      includeUnpublished,
      limit: 6,
    });
    if (chunks.length > 0) effectiveChapterId = null;
  }

  if (chunks.length > 0) {
    if (!subjectId && chunks[0].subject_name) subjectName = chunks[0].subject_name;
    if (!chapterId && chunks[0].chapter_name) chapterName = chunks[0].chapter_name;
  }

  const matchedSubjectId = subjectId || chunks[0]?.subject_id || null;

  if (chunks.length === 0) {
    const fullQTitle = String(question || '').trim() || _stripMcqOptionsForSearch(question).slice(0, 120);
    const groqZero = await _generateGroqLesson({
      question,
      mode,
      subjectName,
      chapterName,
      chunks: [],
      verifiedAnswer: null,
      recentMessages,
    });
    if (groqZero && Array.isArray(groqZero.blocks) && groqZero.blocks.length > 0) {
      const allowedTypes = new Set([
        'heading', 'subheading', 'paragraph', 'definition', 'bullet_list',
        'numbered_steps', 'important_point', 'equation', 'summary',
      ]);
      const mappedBlocks = groqZero.blocks.slice(0, 6).map((rb, idx) => {
        let bType = String(rb.type || 'paragraph').trim().toLowerCase();
        if (!allowedTypes.has(bType)) bType = 'paragraph';
        const items = Array.isArray(rb.items)
          ? rb.items.map((x) => String(x || '').trim()).filter(Boolean)
          : [];
        const content = rb.content != null ? String(rb.content).trim() : null;
        const title = bType === 'heading'
          ? fullQTitle
          : rb.title
            ? String(rb.title).trim()
            : undefined;
        const narration = bType === 'heading'
          ? ''
          : String(rb.narration || content || items.join('. ') || '').trim();
        return {
          id: `blk_${idx + 1}`,
          type: bType,
          title,
          content: bType === 'heading' ? `${subjectName} • ${mode.toUpperCase()} MODE` : content,
          items,
          narration,
          duration_estimate: Math.max(4, Math.ceil((narration || content || '').split(/\s+/).length / 2.4)),
          source_refs: [],
        };
      });
      return {
        lesson: {
          schema_version: '2.0',
          lesson_title: fullQTitle,
          subject: subjectName,
          chapter: '',
          mode,
          language: 'English',
          is_grounded: true,
          missing_info: false,
          conflict_warning: null,
          blocks: mappedBlocks,
        },
        retrieved_sources: [],
        validation_warnings: [],
      };
    }

    return {
      lesson: {
        schema_version: '2.0',
        lesson_title: fullQTitle,
        subject: subjectName,
        chapter: '',
        mode,
        language: 'English',
        is_grounded: false,
        missing_info: true,
        conflict_warning: null,
        blocks: [
          {
            id: 'blk_missing_1',
            type: 'important_point',
            title: 'Ask in Community',
            content:
              'This question or explanation is not available in your study notes yet. Please post your doubt in the Community section so our NEET faculty can help you!',
            narration:
              'This question or explanation is not available in your study notes yet. Please post your doubt in the Community section so our NEET faculty can help you.',
            duration_estimate: 6,
            source_refs: [],
          },
        ],
      },
      retrieved_sources: [],
      validation_warnings: ['No matching published knowledge chunks found; recommended Community section.'],
    };
  }

  const corpus = await _loadSubjectCorpus(pool, {
    subjectId: matchedSubjectId,
    classId: effectiveChapterId ? classId : null,
    chapterId: effectiveChapterId,
    includeUnpublished,
  });

  const makeRef = (c) => ({
    source_id: c.source_id,
    source_title: String(c.source_title || '').replace(/\ballen\b/gi, 'Academy'),
    source_type: c.source_type,
    page_number: c.page_number,
    timestamp_start: c.timestamp_start,
    citation_label: c.citation_label || `${c.source_title}${c.page_number ? ` (p.${c.page_number})` : ''}`,
  });

  const pureTheoryChunks = chunks.filter((c) => !_isPracticeTitle(c.source_title));
  const theoryChunks = pureTheoryChunks.length > 0 ? pureTheoryChunks : chunks;
  const topChunks = theoryChunks.slice(0, 3);
  const sourceRefs = chunks.slice(0, 4).map(makeRef);

  // Rank clean explanatory sentences from retrieved Theory chunks + full corpus theory chunks
  const qNormalized = question.replace(/\bmayer\b/gi, 'mayr');
  const stemForTitle = _stripMcqOptionsForSearch(question);
  const qTerms = _contentWords(stemForTitle);
  const qPhrases = (stemForTitle.toLowerCase().match(/\b[a-zA-Z]{4,}\s+[a-zA-Z]{4,}\b/g) || [])
    .map((p) => p.trim())
    .filter((p) => !['what ', 'who ', 'explain ', 'define ', 'which '].some((prefix) => p.startsWith(prefix)));

  const scoreMap = new Map();
  for (const c of chunks) scoreMap.set(c.chunk_id, c.combined_score || 0);
  const allTheoryForRanking = [
    ...theoryChunks,
    ...corpus.filter((c) => !_isPracticeTitle(c.source_title) && !theoryChunks.some((tc) => tc.chunk_id === c.chunk_id)),
  ];

  const rankedSentences = [];
  const seenSent = new Set();
  for (const c of allTheoryForRanking) {
    const baseChunkScore = scoreMap.get(c.chunk_id) || 0.2;
    for (const sent of _splitCleanSentences(c.text_content)) {
      if (_isMcqNoise(sent)) continue;
      const norm = sent.toLowerCase();
      if (seenSent.has(norm)) continue;
      seenSent.add(norm);
      const sTerms = _contentWords(sent);
      let overlap = 0;
      for (const w of qTerms) if (sTerms.has(w)) overlap++;
      if (overlap === 0 && !scoreMap.has(c.chunk_id)) continue;
      const phraseBonus = qPhrases.reduce((acc, p) => (norm.includes(p) ? acc + 0.55 : acc), 0);
      const score = baseChunkScore * 0.6 + 0.45 * overlap + phraseBonus;
      rankedSentences.push({ score, sent, chunk: c });
    }
  }
  rankedSentences.sort((a, b) => b.score - a.score);

  const topicFocused = rankedSentences.filter((item) => {
    const sTerms = _contentWords(item.sent);
    for (const w of qTerms) if (sTerms.has(w)) return true;
    return false;
  });
  const finalRanked = topicFocused.length >= 2 ? topicFocused : rankedSentences;

  // Detect MCQ options across all formats: (a)-(d), (1)-(4), a)-d), 1)-4), A.-D.
  const mcqOpts = _parseMcqOptions(question);
  const isMcqQuestion = mcqOpts.length >= 2;
  const lessonTitle = String(question || '').trim() || stemForTitle || `${chapterName} Lesson`;

  const qLow = qNormalized.toLowerCase();
  const stemLow = stemForTitle.toLowerCase();
  const isScientistQ = ['mayr', 'linnaeus', 'john ray', 'darwin', 'who is', 'scientist'].some((k) => stemLow.includes(k));
  const wantsDiagram = ['diagram', 'figure', 'fig', 'chart', 'flowchart', 'structure', 'hierarchy', 'binomial'].some((k) => stemLow.includes(k));

  let mcqAnswerPrefix = '';
  let verifiedSupportSent = null;
  let verifiedBreakdown = null;
  if (isMcqQuestion && corpus.length > 0) {
    const verified = _verifyMcqFromAllSources(question, stemForTitle, mcqOpts, corpus);
    if (verified) {
      mcqAnswerPrefix = verified.answer_prefix || '';
      verifiedSupportSent = verified.supporting_sentence || null;
      verifiedBreakdown = verified.option_breakdown || null;
    }
  }

  // Fallback focused-window option scoring for MCQs (high-confidence only)
  const isAssertionReason = qLow.includes('assertion') && qLow.includes('reason');
  const isNegativeMcq = ['is not', 'are not', 'not a ', 'not an ', 'not correct', 'not true', 'incorrect', 'except', 'false', 'wrong']
    .some((k) => stemLow.includes(k));
  if (!mcqAnswerPrefix && isMcqQuestion && !isAssertionReason && !isNegativeMcq && finalRanked.length > 0) {
    const topSent = finalRanked[0].sent;
    const topSentLow = topSent.toLowerCase();
    const topChunkTxt = finalRanked[0].chunk.text_content || '';
    const focusedParts = [topSentLow];
    const idx = topChunkTxt.toLowerCase().indexOf(topSent.slice(0, 40).toLowerCase());
    if (idx !== -1) {
      focusedParts.push(topChunkTxt.slice(Math.max(0, idx - 35), Math.min(topChunkTxt.length, idx + topSent.length + 40)).toLowerCase());
    }
    const focusedBlob = focusedParts.join(' ');

    let allOfTheseLabel = null;
    const scoredOpts = [];
    let sameSentenceHits = 0;
    for (const [optLbl, optTxt] of mcqOpts) {
      const optClean = optTxt.trim();
      const optLow = optClean.toLowerCase();
      if (optLow.includes('all of these') || optLow.includes('all of the above')) {
        allOfTheseLabel = `(${optLbl}) ${optClean}`;
        continue;
      }
      const optWords = (optClean.match(/[a-zA-Z]{4,}/g) || []).map((w) => w.toLowerCase());
      if (optWords.length === 0) continue;
      if (optWords.some((w) => topSentLow.includes(w))) sameSentenceHits++;
      const hits = optWords.filter((w) => focusedBlob.includes(w)).length;
      if (hits === 0) continue;
      let sc = (hits / optWords.length) * 2.0;
      if (focusedBlob.includes(optLow)) sc += 2.0;
      scoredOpts.push({ sc, label: `(${optLbl}) ${optClean}` });
    }
    scoredOpts.sort((a, b) => b.sc - a.sc);
    if (allOfTheseLabel && sameSentenceHits >= 2) {
      mcqAnswerPrefix = `Correct Answer: ${allOfTheseLabel} — ${scoredOpts.map((o) => o.label).join(', ')} are supported by the academy material. `;
    } else if (scoredOpts.length === 1 && scoredOpts[0].sc >= 1.8) {
      mcqAnswerPrefix = `Correct Answer: ${scoredOpts[0].label}. `;
    } else if (scoredOpts.length >= 2 && scoredOpts[0].sc >= 1.5 && scoredOpts[0].sc >= scoredOpts[1].sc + 0.4) {
      mcqAnswerPrefix = `Correct Answer: ${scoredOpts[0].label}. `;
    }
  }

  // If deterministic verification could not confirm an MCQ option, use grounded LLM verifier when configured
  if (!mcqAnswerPrefix && isMcqQuestion) {
    const llmVerified = await _verifyMcqWithGroundedLLM(question, chunks);
    if (llmVerified) {
      mcqAnswerPrefix = llmVerified.answer_prefix;
      verifiedSupportSent = llmVerified.supporting_sentence;
    }
  }

  // Try Groq RAG Reasoner (same engine as NA AI website: openai/gpt-oss-120b)
  const groqParsed = await _generateGroqLesson({
    question,
    mode,
    subjectName,
    chapterName,
    chunks,
    verifiedAnswer: mcqAnswerPrefix || null,
    recentMessages,
  });

  if (groqParsed && Array.isArray(groqParsed.blocks) && groqParsed.blocks.length > 0) {
    const allowedTypes = new Set([
      'heading', 'subheading', 'paragraph', 'definition', 'bullet_list',
      'numbered_steps', 'important_point', 'equation', 'summary',
    ]);
    const mappedBlocks = groqParsed.blocks.slice(0, 6).map((rb, idx) => {
      let bType = String(rb.type || 'paragraph').trim().toLowerCase();
      if (!allowedTypes.has(bType)) bType = 'paragraph';
      const items = Array.isArray(rb.items)
        ? rb.items.map((x) => String(x || '').trim()).filter(Boolean)
        : [];
      const content = rb.content != null ? String(rb.content).trim() : null;
      const title = bType === 'heading'
        ? lessonTitle
        : rb.title
          ? String(rb.title).trim()
          : undefined;
      const narration = bType === 'heading'
        ? ''
        : String(rb.narration || content || items.join('. ') || '').trim();
      return {
        id: `blk_${idx + 1}`,
        type: bType,
        title,
        content: bType === 'heading' ? `${subjectName} • ${mode.toUpperCase()} MODE` : content,
        items,
        narration,
        duration_estimate: Math.max(4, Math.ceil((narration || content || '').split(/\s+/).length / 2.4)),
        source_refs: sourceRefs.slice(0, 2),
      };
    });

    const matchedDiagram = wantsDiagram && !isScientistQ
      ? _pickDiagram(`${effectiveQuery} ${topChunks.map((c) => c.text_content).join(' ').slice(0, 600)}`)
      : null;
    if (matchedDiagram) {
      mappedBlocks.push({
        id: 'blk_diag',
        type: 'diagram',
        title: matchedDiagram.caption,
        diagram_id: matchedDiagram.id,
        diagram_caption: matchedDiagram.caption,
        narration: `Look at the diagram for ${matchedDiagram.caption} on the whiteboard.`,
        duration_estimate: 6,
        source_refs: sourceRefs.slice(0, 1),
      });
    }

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
        lesson_title: lessonTitle,
        subject: subjectName,
        chapter: '',
        mode,
        language: 'English',
        is_grounded: true,
        missing_info: false,
        conflict_warning: null,
        blocks: mappedBlocks,
      },
      retrieved_sources: retrievedSources,
      validation_warnings: [],
    };
  }

  const blocks = [
    {
      id: 'blk_1',
      type: 'heading',
      title: lessonTitle,
      content: `${subjectName} • ${mode.toUpperCase()} MODE`,
      narration: '',
      duration_estimate: 4,
      source_refs: topChunks.slice(0, 1).map(makeRef),
    },
  ];

  // Block 2: Core Concept / Answer & Explanation (1 sentence for MCQs, 2 for concepts, 4 for scientist bio)
  const introCount = isScientistQ ? 4 : isMcqQuestion ? 1 : 2;
  const introSents = finalRanked.slice(0, introCount).map((r) => r.sent.split(/\s+[1-4]\)\s+/)[0].trim());
  let introBody = '';
  if (verifiedSupportSent) {
    introBody = verifiedSupportSent;
  } else if (introSents.length > 0) {
    introBody = introSents.join(' ');
  } else {
    introBody = (topChunks[0].text_content || '')
      .replace(/www\.allen\.in|\[\s*\d+\s*\]|\ballen\b|NEET\s*:\s*Biology/gi, ' ')
      .replace(/\(\d+\)[^.(]*/g, ' ')
      .replace(/\s+/g, ' ')
      .trim()
      .slice(0, 260);
  }
  const introText = `${mcqAnswerPrefix}${introBody}`.trim();
  blocks.push({
    id: 'blk_2',
    type: mode === 'learn' || mode === 'revision' ? 'definition' : 'paragraph',
    title: isMcqQuestion ? 'Answer & Explanation' : isScientistQ ? 'Scientist Profile & Contribution' : 'Core Concept',
    content: introText,
    narration: introText,
    duration_estimate: Math.max(5, Math.ceil(introText.split(/\s+/).length / 2.4)),
    source_refs: topChunks.slice(0, 2).map(makeRef),
  });

  // Block 3a: Option-by-Option Verification for statement / Assertion-Reason / defining MCQs
  if (verifiedBreakdown && verifiedBreakdown.length > 0) {
    const breakdownNarration = verifiedBreakdown.join(' ');
    blocks.push({
      id: `blk_${blocks.length + 1}`,
      type: 'bullet_list',
      title: 'Option-by-Option Verification',
      items: verifiedBreakdown,
      narration: breakdownNarration,
      duration_estimate: Math.max(6, Math.ceil(breakdownNarration.split(/\s+/).length / 2.3)),
      source_refs: sourceRefs,
    });
  }

  // Block 3: Diagram only when explicitly relevant & requested (never on scientist bios)
  const matchedDiagram = wantsDiagram && !isScientistQ ? _pickDiagram(`${effectiveQuery} ${topChunks.map((c) => c.text_content).join(' ').slice(0, 600)}`) : null;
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

  // Block 4: Concise Key Points (2-3 crisp bullets; skipped for scientist bios & direct MCQs)
  const maxBullets = mode === 'doubt' ? 2 : 3;
  const keyPoints = (isScientistQ || isMcqQuestion) ? [] : finalRanked.slice(introCount, introCount + maxBullets).map((r) => r.sent);
  if (keyPoints.length > 0) {
    const bulletNarration = keyPoints.map((p) => (/[.!?]$/.test(p) ? p : `${p}.`)).join(' ');
    blocks.push({
      id: `blk_${blocks.length + 1}`,
      type: 'bullet_list',
      title: mode === 'revision' ? 'High-Yield NEET Points' : 'Key Explanation & Scientific Facts',
      items: keyPoints,
      narration: bulletNarration,
      duration_estimate: Math.max(6, Math.ceil(bulletNarration.split(/\s+/).length / 2.3)),
      source_refs: sourceRefs.slice(0, 3),
    });
  }

  // Block 5: Quick Summary (1 crisp takeaway sentence; omitted on scientist bios & direct MCQs)
  if (!isScientistQ && !isMcqQuestion) {
    const summarySlice = finalRanked.slice(introCount + maxBullets, introCount + maxBullets + 1).map((r) => r.sent);
    const summaryText = summarySlice.length > 0 ? summarySlice.join(' ') : introSents[0] || introBody;
    blocks.push({
      id: 'blk_summary',
      type: 'summary',
      title: 'Quick Summary',
      content: summaryText,
      narration: summaryText,
      duration_estimate: Math.max(4, Math.ceil(summaryText.split(/\s+/).length / 2.4)),
      source_refs: sourceRefs,
    });
  }

  return {
    lesson: {
      schema_version: '2.0',
      lesson_title: lessonTitle,
      subject: subjectName,
      chapter: '',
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

async function _runVisionExtraction({ base64Data, mimeType = 'image/jpeg', userPrompt = '', includeVisualSolution = false }) {
  const cleanB64 = String(base64Data || '').replace(/^data:image\/[a-zA-Z+]+;base64,/, '').trim();
  if (!cleanB64) throw new Error('Image data is empty');
  const dataUrl = `data:${mimeType};base64,${cleanB64}`;

  const promptText = [
    'Transcribe the COMPLETE NEET question, ALL labels (I, II, III, etc.), ALL options (A)/(B)/(C)/(D), and EVERY chemical structure or diagram from this image.',
    'CRITICAL ORGANIC CHEMISTRY & CYCLIC STRUCTURE RULES (NEVER GUESS OR COLLAPSE INTO GENERIC NAMES):',
    '1. Look INSIDE every polygon/ring carefully:',
    '   - 6-membered ring WITH an inner circle OR 3 alternating double bonds attached to -COOH = Benzoic acid (aromatic benzene ring + -COOH). NEVER write just "carboxylic acid" or "acetic acid"!',
    '   - Plain 6-membered hexagon with NO double bonds inside, NO circle, and NO O/N heteroatom attached to -COOH = Cyclohexanecarboxylic acid (saturated C6H11-COOH). NEVER confuse this with Benzoic acid or Acetic acid (CH3COOH)!',
    '   - 6-membered saturated ring containing an O heteroatom inside the ring + -COOH: number C1 at the ring carbon attached to -COOH, and count the shortest path around the ring to the O atom (e.g., O at C3 = oxane-3-carboxylic acid / tetrahydropyran-3-carboxylic acid; O at C4 = oxane-4-carboxylic acid / tetrahydropyran-4-carboxylic acid). State the exact heteroatom position clearly!',
    '   - 6-membered benzene ring (with circle/3 double bonds) + -OH = Phenol; check para/ortho/meta groups carefully (NO2, CH3, Cl, etc., e.g. 4-nitrophenol, 2,4,6-trinitrophenol / picric acid, 4-methylphenol / p-cresol).',
    '   - ONLY write "Acetic acid" or "CH3COOH" if CH3COOH / CH3-COOH is literally printed with NO ring!',
    '   - FORBIDDEN VAGUE WORDS: NEVER write "cyclic acid", "cyclic carboxylic acid", "given ring acid", or "acid I" without writing the FULL EXACT IUPAC NAME (Benzoic acid, Cyclohexanecarboxylic acid, Oxane-3-carboxylic acid, Oxane-4-carboxylic acid, etc.)!',
    '   - Copy the printed question stem WORD-FOR-WORD verbatim in English (for example: "The correct order of acidic strengths of the carboxylic acids is [NEET-II 2016]") — NEVER paraphrase it into Hinglish or write "cyclic acid".',
    '2. Count vertices, bridges, and double bonds accurately for cyclic/bicyclic/tricyclic/polycyclic structures, and compute exact molecular formula CₙHₘ where needed (e.g., isomer questions).',
    '3. For resonance / nitroethene / curved-arrow structures, record EVERY bond (C=C vs C-C, C=N vs C-N, N=O vs N-O⁻), every formal charge (+, -, ⊕) on the exact atom, and whether any atom violates the octet rule.',
    '4. For Physics/Biology diagrams, record every component, arrow direction, value, and label accurately.',
    userPrompt ? `Low-level OCR hint (often misses rings, double bonds & charges — TRUST YOUR OWN VISUAL INSPECTION OF THE IMAGE OVER THIS HINT): ${userPrompt}` : '',
    includeVisualSolution
      ? [
          'Output in TWO tagged blocks:',
          '[QUESTION_TEXT]',
          '<Exact question stem + Compounds/Structures with exact IUPAC descriptions + Options (A)-(D)>',
          '[/QUESTION_TEXT]',
          '[VISUAL_ANSWER_KEY]',
          '<While looking directly at the image, verify the exact correct option and brief chemical/physics/biology proof for each option so there is zero ambiguity.>',
          '[/VISUAL_ANSWER_KEY]',
        ].join('\n')
      : [
          'Output clean plain text in this exact layout:',
          '<Exact question stem>',
          'Compounds / Structures (if drawn):',
          '- <Label or Option>: <Exact IUPAC / structural description including ring type & heteroatom/substituent positions>',
          'Options:',
          '(A) ...',
          '(B) ...',
          '(C) ...',
          '(D) ...',
        ].join('\n'),
  ]
    .filter(Boolean)
    .join('\n');

  const providerErrors = [];

  // 1. Try Google Gemini Vision (best for organic structures & scientific diagrams)
  const geminiKey = (process.env.GEMINI_API_KEY || process.env.GOOGLE_AI_API_KEY || '').trim();
  if (geminiKey) {
    let invalidKeyOrPermission = false;
    const callGeminiModel = async (geminiModel, useExtendedConfig = true, retryOn503 = true) => {
      const genCfg = { temperature: 0.0, maxOutputTokens: 4096 };
      if (useExtendedConfig) {
        if (/gemini-(?:2|3|4|flash-latest|pro-latest)/i.test(geminiModel) && !/lite/i.test(geminiModel)) {
          genCfg.mediaResolution = 'MEDIA_RESOLUTION_HIGH';
        }
        if (/gemini-2\.5-(flash|pro)/i.test(geminiModel) && !/lite/i.test(geminiModel)) {
          genCfg.thinkingConfig = { thinkingBudget: 1024 };
        }
      }
      const resp = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(geminiModel)}:generateContent?key=${encodeURIComponent(geminiKey)}`,
        {
          method: 'POST',
          signal: AbortSignal.timeout(15000),
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            contents: [
              {
                parts: [
                  { text: promptText },
                  { inline_data: { mime_type: mimeType || 'image/jpeg', data: cleanB64 } },
                ],
              },
            ],
            generationConfig: genCfg,
          }),
        }
      );
      if (resp.ok) {
        const data = await resp.json();
        const parts = Array.isArray(data.candidates?.[0]?.content?.parts) ? data.candidates[0].content.parts : [];
        const extracted = (
          parts.filter((p) => p && !p.thought && typeof p.text === 'string').map((p) => p.text).join('\n').trim() ||
          parts.filter((p) => p && typeof p.text === 'string').map((p) => p.text).join('\n').trim()
        );
        if (extracted) {
          _cachedWorkingGeminiModel = geminiModel;
          return extracted;
        }
        providerErrors.push(`Gemini(${geminiModel}:empty_response)`);
      } else {
        const errTxt = await resp.text().catch(() => '');
        if (resp.status === 400 && useExtendedConfig && /Unknown name|mediaResolution|thinkingConfig/i.test(errTxt)) {
          return await callGeminiModel(geminiModel, false, retryOn503);
        }
        if (resp.status === 503 && retryOn503) {
          await new Promise((r) => setTimeout(r, 600));
          return await callGeminiModel(geminiModel, useExtendedConfig, false);
        }
        if ((resp.status === 400 && /API key not valid/i.test(errTxt)) || resp.status === 401 || resp.status === 403) {
          invalidKeyOrPermission = true;
        }
        let errMsg = '';
        try {
          errMsg = JSON.parse(errTxt)?.error?.message || '';
        } catch (_) {}
        console.warn('[NAAI_GEMINI_VISION_WARN]', geminiModel, resp.status, errTxt.slice(0, 220));
        providerErrors.push(`Gemini(${geminiModel}:${resp.status}${errMsg ? ' ' + errMsg.slice(0, 80) : ''})`);
      }
      return '';
    };

    const scoreGeminiVisionModel = (id) => {
      const low = id.toLowerCase();
      let s = 0;
      if (low.includes('3.8') || low.includes('3.6') || low.includes('gemini-4')) s += 40;
      else if (low.includes('gemini-3')) s += 32;
      else if (low.includes('gemini-2.5')) s += 20;
      if (low === 'gemini-flash-latest') s += 28;
      if (low === 'gemini-pro-latest') s += 22;
      if (low.includes('flash')) s += 15;
      if (low.includes('pro')) s += 10;
      if (low.includes('lite')) s -= 60;
      if (low.includes('exp') || low.includes('preview')) s -= 5;
      return s;
    };

    let candidateModels = [];
    if (process.env.GEMINI_VISION_MODEL) {
      candidateModels.push(process.env.GEMINI_VISION_MODEL.trim());
    }
    if (_cachedWorkingGeminiModel) {
      candidateModels.push(_cachedWorkingGeminiModel);
    }

    // Discover active non-image Gemini models live for this API key (cached 15 min)
    if (!_cachedGeminiModels.length || Date.now() > _cachedGeminiModelsExpiry) {
      try {
        const listResp = await fetch(
          `https://generativelanguage.googleapis.com/v1beta/models?key=${encodeURIComponent(geminiKey)}`,
          { signal: AbortSignal.timeout(5000) }
        );
        if (listResp.ok) {
          const listData = await listResp.json();
          const discovered = (listData.models || [])
            .filter((m) => Array.isArray(m.supportedGenerationMethods) && m.supportedGenerationMethods.includes('generateContent'))
            .map((m) => String(m.name || '').replace(/^models\//, ''))
            .filter(
              (id) =>
                id &&
                /gemini/i.test(id) &&
                !/embedding|imagen|veo|tts|audio|-image|image-|computer-use|robotics|deep-research|customtools/i.test(id)
            )
            .sort((a, b) => scoreGeminiVisionModel(b) - scoreGeminiVisionModel(a));
          if (discovered.length > 0) {
            _cachedGeminiModels = discovered;
            _cachedGeminiModelsExpiry = Date.now() + 15 * 60 * 1000;
          }
        } else {
          const errTxt = await listResp.text().catch(() => '');
          if ((listResp.status === 400 && /API key not valid/i.test(errTxt)) || listResp.status === 401 || listResp.status === 403) {
            invalidKeyOrPermission = true;
            providerErrors.push(`Gemini(key:${listResp.status})`);
          }
        }
      } catch (_) {}
    }

    const fallbackPresets = [
      'gemini-3.8-flash',
      'gemini-3.6-flash',
      'gemini-flash-latest',
      'gemini-pro-latest',
      'gemini-flash-lite-latest',
    ];
    candidateModels = [...new Set([...candidateModels, ..._cachedGeminiModels, ...fallbackPresets])].slice(0, 6);

    for (const geminiModel of candidateModels) {
      if (invalidKeyOrPermission) break;
      try {
        const extracted = await callGeminiModel(geminiModel);
        if (extracted) return extracted;
      } catch (err) {
        if (_cachedWorkingGeminiModel === geminiModel) _cachedWorkingGeminiModel = null;
        console.warn('[NAAI_GEMINI_VISION_ERR]', geminiModel, err.message);
        providerErrors.push(`Gemini(${geminiModel}:${err.message})`);
      }
    }
  }

  // 2. Try Groq Vision models (Llama 4 Scout / Maverick if enabled on org)
  const groqKey = (process.env.GROQ_API_KEY || '').trim();
  const groqBaseUrl = (process.env.GROQ_BASE_URL || 'https://api.groq.com/openai/v1').trim();
  if (groqKey) {
    const visionModels = [
      ...(process.env.GROQ_VISION_MODEL ? [process.env.GROQ_VISION_MODEL.trim()] : []),
      'meta-llama/llama-4-scout-17b-16e-instruct',
      'meta-llama/llama-4-maverick-17b-128e-instruct',
    ];
    for (const vModel of [...new Set(visionModels)]) {
      try {
        const resp = await fetch(`${groqBaseUrl}/chat/completions`, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            Authorization: `Bearer ${groqKey}`,
          },
          body: JSON.stringify({
            model: vModel,
            temperature: 0.1,
            max_tokens: 1000,
            messages: [
              {
                role: 'user',
                content: [
                  { type: 'text', text: promptText },
                  { type: 'image_url', image_url: { url: dataUrl } },
                ],
              },
            ],
          }),
        });
        if (resp.ok) {
          const data = await resp.json();
          const extracted = String(data.choices?.[0]?.message?.content || '').trim();
          if (extracted) return extracted;
        } else {
          const errTxt = await resp.text().catch(() => '');
          console.warn('[NAAI_GROQ_VISION_WARN]', vModel, resp.status, errTxt.slice(0, 180));
          providerErrors.push(`Groq(${vModel}:${resp.status})`);
        }
      } catch (err) {
        console.warn('[NAAI_GROQ_VISION_ERR]', vModel, err.message);
        providerErrors.push(`Groq(${vModel}:${err.message})`);
      }
    }
  }

  // 3. Fallback to OpenAI Vision (gpt-4o-mini) if configured
  const openAiKey = (process.env.OPENAI_API_KEY || process.env.CHATGPT_API_KEY || '').trim();
  if (openAiKey) {
    try {
      const OpenAI = require('openai');
      const client = new OpenAI({ apiKey: openAiKey, timeout: 20000 });
      const resp = await client.chat.completions.create({
        model: 'gpt-4o-mini',
        temperature: 0.1,
        max_tokens: 1000,
        messages: [
          {
            role: 'user',
            content: [
              { type: 'text', text: promptText },
              { type: 'image_url', image_url: { url: dataUrl } },
            ],
          },
        ],
      });
      const extracted = String(resp.choices?.[0]?.message?.content || '').trim();
      if (extracted) return extracted;
    } catch (err) {
      console.warn('[NAAI_OPENAI_VISION_WARN]', err.message);
      providerErrors.push(`OpenAI(${err.status || err.message})`);
    }
  }

  throw new Error(
    `Could not recognise photo/diagram (${providerErrors.join(', ') || 'no Vision API enabled'}). Add GEMINI_API_KEY, enable Llama-4 Vision in Groq, or top up OpenAI credits.`
  );
}

async function extractQuestionFromImage({ base64Data, mimeType = 'image/jpeg', userPrompt = '' }) {
  const raw = await _runVisionExtraction({ base64Data, mimeType, userPrompt, includeVisualSolution: false });
  return raw;
}

async function extractQuestionAndSolutionFromImage({ base64Data, mimeType = 'image/jpeg', userPrompt = '' }) {
  const raw = await _runVisionExtraction({ base64Data, mimeType, userPrompt, includeVisualSolution: true });
  const qMatch = raw.match(/\[QUESTION_TEXT\]([\s\S]*?)\[\/QUESTION_TEXT\]/i);
  const vMatch = raw.match(/\[VISUAL_ANSWER_KEY\]([\s\S]*?)\[\/VISUAL_ANSWER_KEY\]/i);
  if (qMatch && qMatch[1].trim()) {
    return {
      questionText: qMatch[1].trim(),
      visualSolution: vMatch ? vMatch[1].trim() : '',
    };
  }
  return { questionText: raw.trim(), visualSolution: '' };
}

async function transcribeAudio({ buffer, mimeType = 'audio/m4a', filename = 'voice.m4a' }) {
  if (!buffer || buffer.length === 0) throw new Error('Audio buffer is empty');

  const groqKey = (process.env.GROQ_API_KEY || '').trim();
  const groqBaseUrl = (process.env.GROQ_BASE_URL || 'https://api.groq.com/openai/v1').trim();
  let transcript = '';

  if (groqKey) {
    const form = new FormData();
    const blob = new Blob([buffer], { type: mimeType });
    form.append('file', blob, filename);
    form.append('model', process.env.GROQ_WHISPER_MODEL || 'whisper-large-v3-turbo');
    form.append('language', 'en');
    form.append('prompt', 'NEET Biology, Chemistry, Physics, NCERT, IUPAC nomenclature, transcribe in Roman Hinglish or English');

    const resp = await fetch(`${groqBaseUrl}/audio/transcriptions`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${groqKey}`,
      },
      body: form,
    });

    if (resp.ok) {
      const data = await resp.json();
      transcript = String(data.text || '').trim();
    } else {
      const errTxt = await resp.text();
      console.warn('[NAAI_GROQ_WHISPER_WARN]', resp.status, errTxt.slice(0, 160));
    }
  }

  // Convert Devanagari transcript to clean Roman Hinglish/English for question input
  if (transcript && /[\u0900-\u097F]/.test(transcript) && groqKey) {
    for (const mName of [...new Set([process.env.GROQ_MODEL || 'openai/gpt-oss-120b', 'openai/gpt-oss-20b', 'qwen/qwen3.8-27b'])]) {
      try {
        const tResp = await fetch(`${groqBaseUrl}/chat/completions`, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            Authorization: `Bearer ${groqKey}`,
          },
          body: JSON.stringify({
            model: mName,
            temperature: 0.1,
            max_tokens: 300,
            messages: [
              {
                role: 'system',
                content: 'Transliterate the spoken Hindi/Hinglish text directly into Roman script Hinglish/English (no Devanagari). Output ONLY the converted text.',
              },
              { role: 'user', content: transcript },
            ],
          }),
        });
        if (tResp.ok) {
          const td = await tResp.json();
          const roman = String(td.choices?.[0]?.message?.content || '').trim();
          if (roman && !/[\u0900-\u097F]/.test(roman)) {
            transcript = roman;
            break;
          }
        }
      } catch (_) {}
    }
  }

  if (transcript) return transcript;

  const openAiKey = (process.env.OPENAI_API_KEY || process.env.CHATGPT_API_KEY || '').trim();
  if (!openAiKey) {
    throw new Error('Voice transcription API key is not configured');
  }

  const form = new FormData();
  const blob = new Blob([buffer], { type: mimeType });
  form.append('file', blob, filename);
  form.append('model', 'whisper-1');
  form.append('prompt', 'NEET Physics, Chemistry, Biology, Hinglish, NCERT');

  const resp = await fetch('https://api.openai.com/v1/audio/transcriptions', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${openAiKey}`,
    },
    body: form,
  });

  if (!resp.ok) {
    const errTxt = await resp.text();
    throw new Error(`Voice transcription failed (${resp.status}): ${errTxt.slice(0, 160)}`);
  }

  const data = await resp.json();
  return String(data.text || '').trim();
}

function detectIncompleteStructureOcr(ocrText) {
  const raw = String(ocrText || '').trim();
  if (!raw || raw.length < 6) {
    return { isIncompleteDiagram: true, reason: 'Photo mein readable question text nahi mila.' };
  }

  const lines = raw
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter(Boolean);

  // Common stems where visual structure / diagram / ring connectivity is essential
  const diagramStem =
    /\b(isomer of others|contributing structure|resonating structure|following compound|following structure|given structure|given figure|shown in (the )?figure|shown below|shown above|above diagram|circuit shown|following graph|identify [a-z]\b|major product|product [a-z]\b)\b/i.test(
      raw
    );
  const acidStrengthCompoundStem =
    /\b(acidic strength|basic strength|most acidic|most basic|least acidic|pka|pkb|stability order)\b/i.test(raw) &&
    (/\b(acids?|carboxylic|compound|compounds|following|order)\b/i.test(raw) || raw.match(/\b(?:I|II|III|IV)\b/g)?.length >= 2);

  // Check if options compare labels like I, II, III (without defining their IUPAC names)
  const comparesRomanLabels =
    /\b(?:III|II)\s*[><=,]|\bI\s*[><=]\s*II\b/i.test(raw) ||
    ((raw.match(/\b(?:I|II|III|IV)\b/g) || []).length >= 3 && acidStrengthCompoundStem);
  const hasFullIupacNames =
    /\b(?:acid|phenol|cresol|benzene|cyclohexane|oxane|pyran|butane|pentane|methane|ethane|propane|aniline|toluene|ester|ketone|aldehyde|nitrile|amide)\b/i.test(
      raw.replace(/\bcarboxylic acids?\b/gi, '')
    );

  // Isolated chemical fragments typical of partial bond-line OCR (COOH, OH, NO2, I, II, III, CH2, +)
  const bodyLines = lines.slice(1);
  const fragmentTokens = raw.match(/\b(?:COOH|OH|NO2|O2N|CH3|CH2|CH|NH2|NH|SH|CN|CHO|Cl|Br|I|II|III|IV)\b/g) || [];
  const optionMarkers = raw.match(/(?:^|\s)(\([A-Da-d1-4]\)|[A-Da-d]\))/g) || [];
  const hasRealWordsInOptions = bodyLines.filter(
    (l) => !/^(\(?[A-Da-d1-4]\)?|[I]{1,3}|IV|OH|COOH|NO2|O2N|CH2|CH3|N|O|[+\-⊕=0-9\s]+)$/i.test(l) && l.length > 10
  ).length;

  if (comparesRomanLabels && !hasFullIupacNames) {
    return {
      isIncompleteDiagram: true,
      reason:
        'Is photo mein labeled chemical structures (I, II, III) drawn hain jo sirf text OCR se read nahi ho sakte. Galat answer se bachne ke liye Vision AI (GEMINI_API_KEY) zaroori hai.',
    };
  }

  if ((diagramStem || acidStrengthCompoundStem) && (hasRealWordsInOptions < 2 || fragmentTokens.length >= 2)) {
    return {
      isIncompleteDiagram: true,
      reason:
        'Is photo mein chemical ring/structure ya diagram hai jo text OCR se poora read nahi ho sakta. Galat answer se bachne ke liye Vision AI (GEMINI_API_KEY) zaroori hai.',
    };
  }

  // Only tiny fragments and almost no sentence prose at all
  const normalWords = raw.match(/[a-zA-Z]{4,}/g) || [];
  if (normalWords.length < 3 && optionMarkers.length < 2) {
    return {
      isIncompleteDiagram: true,
      reason: 'Photo mein sirf diagram ya adhoore symbols hain — Vision AI (GEMINI_API_KEY) ke bina text extract nahi ho sakta.',
    };
  }

  return { isIncompleteDiagram: false, reason: '' };
}

async function cleanupOcrQuestionWithLlm(ocrText) {
  const groqKey = (process.env.GROQ_API_KEY || '').trim();
  const groqBaseUrl = (process.env.GROQ_BASE_URL || 'https://api.groq.com/openai/v1').trim();
  if (!groqKey) return String(ocrText || '').trim();

  const models = [
    ...new Set([
      (process.env.GROQ_MODEL || 'openai/gpt-oss-120b').trim(),
      'openai/gpt-oss-20b',
      'qwen/qwen3.8-27b',
    ]),
  ];

  const systemPrompt = [
    'You clean raw OCR text extracted from a NEET Physics/Chemistry/Biology MCQ photo into crisp, well-formatted plain text.',
    'STRICT RULES:',
    '1. Preserve the exact meaning, numerical values, formulas, units, and options (A), (B), (C), (D) from the OCR text. Clean up broken line wraps, 2-column merges, watermarks (like PW, Question 9), and stray OCR noise.',
    '2. Format cleanly: question stem first, then each option on its own line starting with (A), (B), (C), (D).',
    '3. CRITICAL SAFETY RULE: NEVER guess, invent, or hallucinate missing cyclic rings, chemical bond-line structures, substituent positions, formal charges, arrows, circuit diagrams, or missing options that are NOT explicitly readable in the OCR text.',
    '4. If the OCR text asks about drawn compounds/structures/diagrams/circuits/graphs, OR compares labels like I, II, III / (A) III > II > I where what I, II, III actually look like is missing or only partial fragments (e.g. COOH, OH) appear in the OCR, output ONLY the exact token: NEEDS_VISION_DIAGRAM',
    '5. Do NOT answer or explain the question. Return ONLY the formatted question text (or NEEDS_VISION_DIAGRAM).',
  ].join('\n');

  for (const modelName of models) {
    try {
      const resp = await fetch(`${groqBaseUrl}/chat/completions`, {
        method: 'POST',
        signal: AbortSignal.timeout(15000),
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${groqKey}`,
        },
        body: JSON.stringify({
          model: modelName,
          temperature: 0.05,
          max_tokens: 900,
          messages: [
            { role: 'system', content: systemPrompt },
            { role: 'user', content: `Raw OCR text:\n${String(ocrText || '').trim()}` },
          ],
        }),
      });
      if (resp.ok) {
        const data = await resp.json();
        const cleaned = String(data.choices?.[0]?.message?.content || '').trim();
        if (cleaned) return cleaned;
      }
    } catch (err) {
      console.warn('[NAAI_OCR_CLEANUP_WARN]', modelName, err.message);
    }
  }
  return String(ocrText || '').trim();
}

async function extractImageQuestionWithFallback({ base64Data = '', mimeType = 'image/jpeg', ocrHint = '' }) {
  const cleanB64 = String(base64Data || '').replace(/^data:image\/[a-zA-Z+]+;base64,/, '').trim();
  let visionErr = '';

  if (cleanB64) {
    try {
      const { questionText, visualSolution } = await extractQuestionAndSolutionFromImage({
        base64Data: cleanB64,
        mimeType,
        userPrompt: ocrHint,
      });
      if (questionText && questionText.trim().length >= 6) {
        return {
          success: true,
          method: 'vision',
          text: questionText.trim(),
          visual_solution: visualSolution || '',
        };
      }
    } catch (err) {
      visionErr = err.message || 'Vision unavailable';
      console.warn('[NAAI_VISION_EXTRACT_FALLBACK]', visionErr);
    }
  }

  const hasGeminiKey = Boolean((process.env.GEMINI_API_KEY || process.env.GOOGLE_AI_API_KEY || '').trim());
  const formatVisionBlockReason = (baseReason) => {
    if (hasGeminiKey && visionErr) {
      return `GEMINI_API_KEY server par set hai lekin Vision call fail hua (${visionErr}). Key/quota ya internet check karein.`;
    }
    return baseReason;
  };

  const rawOcr = String(ocrHint || '').trim();
  if (rawOcr.length < 6) {
    const err = new Error(
      formatVisionBlockReason('Photo se question extract nahi ho paya (readable text nahi mila aur Vision API active nahi hai).')
    );
    err.statusCode = 422;
    err.requiresVision = true;
    throw err;
  }

  const check = detectIncompleteStructureOcr(rawOcr);
  if (check.isIncompleteDiagram) {
    const err = new Error(formatVisionBlockReason(check.reason));
    err.statusCode = 422;
    err.requiresVision = true;
    err.rawOcr = rawOcr;
    throw err;
  }

  const cleaned = await cleanupOcrQuestionWithLlm(rawOcr);
  if (!cleaned || /NEEDS_VISION_DIAGRAM/i.test(cleaned)) {
    const err = new Error(
      formatVisionBlockReason(
        'Is photo mein diagram/chemical structure hai jo sirf OCR se sahi extract nahi ho sakta. Server par GEMINI_API_KEY Vision API add karein ya question text mein likhein.'
      )
    );
    err.statusCode = 422;
    err.requiresVision = true;
    err.rawOcr = rawOcr;
    throw err;
  }

  return { success: true, method: 'ocr_cleanup', text: cleaned };
}

module.exports = {
  ensureNaAiSchemaAndSeed,
  hybridRetrieve,
  generateGroundedLesson,
  ingestPdfSource,
  ingestYoutubeSource,
  extractQuestionFromImage,
  extractImageQuestionWithFallback,
  transcribeAudio,
};

