const crypto = require('crypto');
const { hybridRetrieve } = require('./naAiService');
const { normalizeScientificSpeech } = require('./scientificSpeechNormalizer');

// Simple in-memory LRU cache for TTS MP3 buffers (up to 80 slides)
const _ttsCache = new Map();
const MAX_TTS_CACHE = 80;
let _openAiCooldownUntil = 0;

let _sessionSchemaReady = false;

async function ensureSessionTables(pool) {
  if (_sessionSchemaReady) return;
  try {
    await pool.query(`
      CREATE TABLE IF NOT EXISTS naai_session_progress (
        id SERIAL PRIMARY KEY,
        user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        session_id VARCHAR(120) NOT NULL,
        course_id VARCHAR(60),
        subject_slug VARCHAR(40),
        chapter_name VARCHAR(180),
        topic_title VARCHAR(200),
        last_slide INTEGER DEFAULT 1,
        total_slides INTEGER DEFAULT 1,
        completed BOOLEAN DEFAULT FALSE,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        UNIQUE(user_id, session_id)
      );
    `);
    _sessionSchemaReady = true;
  } catch (err) {
    console.error('[NAAI_SESSION_SCHEMA_ERR]', err.message);
  }
}

// Curated NEET Syllabus Catalog matching Jeet AI's AI Course + AI Session experience
const NEET_CATALOG = [
  {
    id: 'neet-xi',
    title: 'NEET XI',
    subtitle: 'Physics, Chemistry & Biology',
    duration_label: '240+ Hr',
    practice_papers: 106,
    tests_count: 18,
    subjects: [
      {
        slug: 'physics',
        name: 'Physics',
        practice_papers: 32,
        tests_count: 6,
        chapters: [
          {
            id: 'phy11-1',
            name: 'Units and Measurements',
            practice_papers: 2,
            sessions: [
              { id: 'phy11-1-1', title: 'Introduction to Physical Quantities & Units', duration_min: 35, tag: 'NEET - XI' },
              { id: 'phy11-1-2', title: 'Dimensional Analysis and its Applications', duration_min: 40, tag: 'NEET - XI' },
              { id: 'phy11-1-3', title: 'Errors, Significant Figures & Vernier Calipers', duration_min: 40, tag: 'NEET - XI' },
            ],
          },
          {
            id: 'phy11-2',
            name: 'Motion in a Straight Line',
            practice_papers: 2,
            sessions: [
              { id: 'phy11-2-1', title: 'Distance, Displacement, Speed & Velocity', duration_min: 35, tag: 'NEET - XI' },
              { id: 'phy11-2-2', title: 'Kinematic Equations & Motion under Gravity', duration_min: 40, tag: 'NEET - XI' },
              { id: 'phy11-2-3', title: 'Kinematic Quantities on Graphs (x-t, v-t, a-t)', duration_min: 40, tag: 'NEET - XI' },
              { id: 'phy11-2-4', title: 'Relative Motion in 1D', duration_min: 40, tag: 'NEET - XI' },
            ],
          },
          {
            id: 'phy11-3',
            name: 'Motion in a Plane',
            practice_papers: 2,
            sessions: [
              { id: 'phy11-3-1', title: 'Vectors, Resolution & Dot/Cross Product', duration_min: 40, tag: 'NEET - XI' },
              { id: 'phy11-3-2', title: 'Projectile Motion (Ground & Inclined)', duration_min: 45, tag: 'NEET - XI' },
              { id: 'phy11-3-3', title: 'Relative Motion in 2D (River-Swimmer & Rain-Man)', duration_min: 40, tag: 'NEET - XI' },
              { id: 'phy11-3-4', title: 'Uniform Circular Motion', duration_min: 35, tag: 'NEET - XI' },
            ],
          },
          {
            id: 'phy11-4',
            name: 'Laws of Motion',
            practice_papers: 2,
            sessions: [
              { id: 'phy11-4-1', title: "Newton's Laws, Impulse & Free Body Diagrams", duration_min: 40, tag: 'NEET - XI' },
              { id: 'phy11-4-2', title: 'Pulley-Block Constraints & Pseudo Force', duration_min: 45, tag: 'NEET - XI' },
              { id: 'phy11-4-3', title: 'Static & Kinetic Friction + Banking of Roads', duration_min: 40, tag: 'NEET - XI' },
            ],
          },
          {
            id: 'phy11-5',
            name: 'Work, Energy and Power',
            practice_papers: 2,
            sessions: [
              { id: 'phy11-5-1', title: 'Work-Energy Theorem & Conservative Forces', duration_min: 40, tag: 'NEET - XI' },
              { id: 'phy11-5-2', title: 'Vertical Circular Motion & Collisions', duration_min: 45, tag: 'NEET - XI' },
            ],
          },
          {
            id: 'phy11-6',
            name: 'System of Particles & Rotational Motion',
            practice_papers: 2,
            sessions: [
              { id: 'phy11-6-1', title: 'Centre of Mass & Moment of Inertia', duration_min: 45, tag: 'NEET - XI' },
              { id: 'phy11-6-2', title: 'Torque, Angular Momentum & Rolling Motion', duration_min: 45, tag: 'NEET - XI' },
            ],
          },
          {
            id: 'phy11-7',
            name: 'Gravitation',
            practice_papers: 2,
            sessions: [
              { id: 'phy11-7-1', title: 'Variation of g, Gravitational Potential & Escape Velocity', duration_min: 40, tag: 'NEET - XI' },
              { id: 'phy11-7-2', title: "Kepler's Laws & Orbital Motion of Satellites", duration_min: 35, tag: 'NEET - XI' },
            ],
          },
          {
            id: 'phy11-8',
            name: 'Thermodynamics & Kinetic Theory',
            practice_papers: 2,
            sessions: [
              { id: 'phy11-8-1', title: 'First Law of Thermodynamics & PV Processes', duration_min: 40, tag: 'NEET - XI' },
              { id: 'phy11-8-2', title: 'Kinetic Theory of Gases & Degrees of Freedom', duration_min: 40, tag: 'NEET - XI' },
            ],
          },
          {
            id: 'phy11-9',
            name: 'Oscillations & Waves',
            practice_papers: 2,
            sessions: [
              { id: 'phy11-9-1', title: 'Simple Harmonic Motion (SHM) & Pendulum', duration_min: 40, tag: 'NEET - XI' },
              { id: 'phy11-9-2', title: 'Standing Waves, Organ Pipes & Beats', duration_min: 40, tag: 'NEET - XI' },
            ],
          },
        ],
      },
      {
        slug: 'chemistry',
        name: 'Chemistry',
        practice_papers: 34,
        tests_count: 6,
        chapters: [
          {
            id: 'chem11-1',
            name: 'Some Basic Concepts of Chemistry',
            practice_papers: 2,
            sessions: [
              { id: 'chem11-1-1', title: 'Mole Concept, Molar Mass & Avogadro Number', duration_min: 40, tag: 'NEET - XI' },
              { id: 'chem11-1-2', title: 'Stoichiometry, Limiting Reagent & Molarity', duration_min: 40, tag: 'NEET - XI' },
            ],
          },
          {
            id: 'chem11-2',
            name: 'Structure of Atom',
            practice_papers: 2,
            sessions: [
              { id: 'chem11-2-1', title: 'Bohr Model, Hydrogen Spectrum & Rydberg Formula', duration_min: 40, tag: 'NEET - XI' },
              { id: 'chem11-2-2', title: 'Quantum Numbers, Orbitals & Electronic Configuration', duration_min: 40, tag: 'NEET - XI' },
            ],
          },
          {
            id: 'chem11-3',
            name: 'Chemical Bonding & Molecular Structure',
            practice_papers: 2,
            sessions: [
              { id: 'chem11-3-1', title: 'VSEPR Theory, Hybridization & Bond Angles', duration_min: 45, tag: 'NEET - XI' },
              { id: 'chem11-3-2', title: 'Molecular Orbital Theory (MOT) & Bond Order', duration_min: 40, tag: 'NEET - XI' },
            ],
          },
          {
            id: 'chem11-4',
            name: 'Thermodynamics & Equilibrium',
            practice_papers: 2,
            sessions: [
              { id: 'chem11-4-1', title: 'Enthalpy, Hess Law & Gibbs Free Energy (ΔG)', duration_min: 40, tag: 'NEET - XI' },
              { id: 'chem11-4-2', title: "Kp, Kc & Le Chatelier's Principle", duration_min: 40, tag: 'NEET - XI' },
              { id: 'chem11-4-3', title: 'Ionic Equilibrium: pH, Buffer Solutions & Ksp', duration_min: 45, tag: 'NEET - XI' },
            ],
          },
          {
            id: 'chem11-5',
            name: 'Organic Chemistry: Basic Principles & Hydrocarbons',
            practice_papers: 3,
            sessions: [
              { id: 'chem11-5-1', title: 'IUPAC Nomenclature & Structural Isomerism', duration_min: 40, tag: 'NEET - XI' },
              { id: 'chem11-5-2', title: 'Inductive, Resonance & Hyperconjugation (GOC)', duration_min: 45, tag: 'NEET - XI' },
              { id: 'chem11-5-3', title: 'Alkanes, Alkenes (Markovnikov) & Aromaticity', duration_min: 45, tag: 'NEET - XI' },
            ],
          },
        ],
      },
      {
        slug: 'biology',
        name: 'Biology',
        practice_papers: 40,
        tests_count: 6,
        chapters: [
          {
            id: 'bio11-1',
            name: 'The Living World & Biological Classification',
            practice_papers: 2,
            sessions: [
              { id: 'bio11-1-1', title: 'Binomial Nomenclature & Taxonomic Hierarchy', duration_min: 35, tag: 'NEET - XI' },
              { id: 'bio11-1-2', title: 'Five Kingdom Classification: Monera, Protista, Fungi', duration_min: 40, tag: 'NEET - XI' },
            ],
          },
          {
            id: 'bio11-2',
            name: 'Plant & Animal Kingdom',
            practice_papers: 2,
            sessions: [
              { id: 'bio11-2-1', title: 'Algae, Bryophytes, Pteridophytes & Gymnosperms', duration_min: 40, tag: 'NEET - XI' },
              { id: 'bio11-2-2', title: 'Animal Kingdom Phyla & Symmetry Classification', duration_min: 45, tag: 'NEET - XI' },
            ],
          },
          {
            id: 'bio11-3',
            name: 'Cell: The Unit of Life & Cell Division',
            practice_papers: 2,
            sessions: [
              { id: 'bio11-3-1', title: 'Prokaryotic vs Eukaryotic Cell & Organelles', duration_min: 40, tag: 'NEET - XI' },
              { id: 'bio11-3-2', title: 'Mitosis vs Meiosis I (Prophase I Stages)', duration_min: 40, tag: 'NEET - XI' },
            ],
          },
          {
            id: 'bio11-4',
            name: 'Photosynthesis & Respiration in Plants',
            practice_papers: 2,
            sessions: [
              { id: 'bio11-4-1', title: 'Light Reaction, Calvin Cycle (C3) & C4 Pathway', duration_min: 45, tag: 'NEET - XI' },
              { id: 'bio11-4-2', title: 'Glycolysis, Krebs Cycle & Electron Transport Chain', duration_min: 45, tag: 'NEET - XI' },
            ],
          },
          {
            id: 'bio11-5',
            name: 'Human Physiology',
            practice_papers: 3,
            sessions: [
              { id: 'bio11-5-1', title: 'Oxygen Dissociation Curve & Breathing Regulation', duration_min: 40, tag: 'NEET - XI' },
              { id: 'bio11-5-2', title: 'Cardiac Cycle, Heart Sounds & ECG Interpretation', duration_min: 45, tag: 'NEET - XI' },
              { id: 'bio11-5-3', title: 'Nephron Counter-Current Mechanism & Urine Formation', duration_min: 45, tag: 'NEET - XI' },
              { id: 'bio11-5-4', title: 'Nerve Impulse Conduction & Synaptic Transmission', duration_min: 40, tag: 'NEET - XI' },
            ],
          },
        ],
      },
    ],
  },
  {
    id: 'neet-xii',
    title: 'NEET XII',
    subtitle: 'Physics, Chemistry & Biology',
    duration_label: '210+ Hr',
    practice_papers: 98,
    tests_count: 16,
    subjects: [
      {
        slug: 'physics',
        name: 'Physics',
        practice_papers: 30,
        tests_count: 5,
        chapters: [
          {
            id: 'phy12-1',
            name: 'Electrostatics & Capacitance',
            practice_papers: 2,
            sessions: [
              { id: 'phy12-1-1', title: "Coulomb's Law, Electric Field & Gauss's Law", duration_min: 45, tag: 'NEET - XII' },
              { id: 'phy12-1-2', title: 'Electric Potential, Dipole & Capacitor Combinations', duration_min: 45, tag: 'NEET - XII' },
            ],
          },
          {
            id: 'phy12-2',
            name: 'Current Electricity',
            practice_papers: 2,
            sessions: [
              { id: 'phy12-2-1', title: "Drift Velocity, Ohm's Law & Kirchhoff's Rules", duration_min: 40, tag: 'NEET - XII' },
              { id: 'phy12-2-2', title: 'Wheatstone Bridge, Meter Bridge & Potentiometer', duration_min: 40, tag: 'NEET - XII' },
            ],
          },
          {
            id: 'phy12-3',
            name: 'Magnetism, EMI & Alternating Current',
            practice_papers: 3,
            sessions: [
              { id: 'phy12-3-1', title: 'Biot-Savart Law, Ampere Law & Moving Charge Force', duration_min: 45, tag: 'NEET - XII' },
              { id: 'phy12-3-2', title: "Faraday's Law, Lenz's Law & Motional EMF", duration_min: 40, tag: 'NEET - XII' },
              { id: 'phy12-3-3', title: 'LCR Series Circuit, Resonance & Power Factor', duration_min: 45, tag: 'NEET - XII' },
            ],
          },
          {
            id: 'phy12-4',
            name: 'Optics & Modern Physics',
            practice_papers: 3,
            sessions: [
              { id: 'phy12-4-1', title: 'Ray Optics: Lenses, Prisms & Total Internal Reflection', duration_min: 45, tag: 'NEET - XII' },
              { id: 'phy12-4-2', title: "Wave Optics: YDSE Interference & Diffraction", duration_min: 40, tag: 'NEET - XII' },
              { id: 'phy12-4-3', title: 'Photoelectric Effect, Bohr Atom & Nuclear Decay', duration_min: 45, tag: 'NEET - XII' },
              { id: 'phy12-4-4', title: 'Semiconductors, PN Junction & Logic Gates', duration_min: 40, tag: 'NEET - XII' },
            ],
          },
        ],
      },
      {
        slug: 'chemistry',
        name: 'Chemistry',
        practice_papers: 32,
        tests_count: 5,
        chapters: [
          {
            id: 'chem12-1',
            name: 'Solutions, Electrochemistry & Kinetics',
            practice_papers: 3,
            sessions: [
              { id: 'chem12-1-1', title: "Raoult's Law, Colligative Properties & van't Hoff Factor", duration_min: 40, tag: 'NEET - XII' },
              { id: 'chem12-1-2', title: 'Nernst Equation, Conductance & Faraday Laws', duration_min: 45, tag: 'NEET - XII' },
              { id: 'chem12-1-3', title: 'Rate Law, First Order Kinetics & Arrhenius Equation', duration_min: 40, tag: 'NEET - XII' },
            ],
          },
          {
            id: 'chem12-2',
            name: 'd & f Block & Coordination Compounds',
            practice_papers: 2,
            sessions: [
              { id: 'chem12-2-1', title: 'Crystal Field Theory (CFT), Hybridization & Isomerism', duration_min: 45, tag: 'NEET - XII' },
            ],
          },
          {
            id: 'chem12-3',
            name: 'Organic Chemistry Class 12',
            practice_papers: 3,
            sessions: [
              { id: 'chem12-3-1', title: 'SN1 vs SN2 Reactions in Haloalkanes', duration_min: 40, tag: 'NEET - XII' },
              { id: 'chem12-3-2', title: 'Alcohols, Phenols & Aldol / Cannizzaro Reactions', duration_min: 45, tag: 'NEET - XII' },
              { id: 'chem12-3-3', title: 'Amines Basicity & Diazonium Salt Reactions', duration_min: 40, tag: 'NEET - XII' },
            ],
          },
        ],
      },
      {
        slug: 'biology',
        name: 'Biology',
        practice_papers: 36,
        tests_count: 6,
        chapters: [
          {
            id: 'bio12-1',
            name: 'Reproduction & Genetics',
            practice_papers: 3,
            sessions: [
              { id: 'bio12-1-1', title: 'Double Fertilization & Embryo Sac Development', duration_min: 40, tag: 'NEET - XII' },
              { id: 'bio12-1-2', title: 'Human Gametogenesis, Menstrual Cycle & Hormones', duration_min: 45, tag: 'NEET - XII' },
              { id: 'bio12-1-3', title: 'Mendelian Inheritance, Linkage & Pedigree Analysis', duration_min: 45, tag: 'NEET - XII' },
              { id: 'bio12-1-4', title: 'DNA Replication, Transcription, Lac Operon & Genetic Code', duration_min: 45, tag: 'NEET - XII' },
            ],
          },
          {
            id: 'bio12-2',
            name: 'Biotechnology & Ecology',
            practice_papers: 2,
            sessions: [
              { id: 'bio12-2-1', title: 'PCR, Restriction Enzymes & Recombinant DNA (pBR322)', duration_min: 40, tag: 'NEET - XII' },
              { id: 'bio12-2-2', title: 'Population Growth Models, Ecological Pyramids & Biodiversity', duration_min: 40, tag: 'NEET - XII' },
            ],
          },
        ],
      },
    ],
  },
  {
    id: 'neet-crash',
    title: 'NEET Crash Course',
    subtitle: 'High-Yield 720-Mark Revision',
    duration_label: '150+ Hr',
    practice_papers: 60,
    tests_count: 15,
    subjects: [
      {
        slug: 'physics',
        name: 'Physics',
        practice_papers: 20,
        tests_count: 5,
        chapters: [
          {
            id: 'crash-phy-1',
            name: 'High-Yield Mechanics & Electrostatics Sprint',
            practice_papers: 4,
            sessions: [
              { id: 'crash-phy-1-1', title: 'Top 10 NEET Mechanics Formulas & Shortcuts', duration_min: 30, tag: 'CRASH' },
              { id: 'crash-phy-1-2', title: 'Current Electricity & Capacitor Circuits One-Shot', duration_min: 35, tag: 'CRASH' },
              { id: 'crash-phy-1-3', title: 'Modern Physics & Logic Gates Guaranteed 28 Marks', duration_min: 30, tag: 'CRASH' },
            ],
          },
        ],
      },
      {
        slug: 'chemistry',
        name: 'Chemistry',
        practice_papers: 20,
        tests_count: 5,
        chapters: [
          {
            id: 'crash-chem-1',
            name: 'High-Yield Physical & Organic Named Reactions',
            practice_papers: 4,
            sessions: [
              { id: 'crash-chem-1-1', title: 'All Named Organic Reactions in 35 Minutes', duration_min: 35, tag: 'CRASH' },
              { id: 'crash-chem-1-2', title: 'Coordination CFT & Chemical Bonding Rapid Fire', duration_min: 30, tag: 'CRASH' },
            ],
          },
        ],
      },
      {
        slug: 'biology',
        name: 'Biology',
        practice_papers: 20,
        tests_count: 5,
        chapters: [
          {
            id: 'crash-bio-1',
            name: 'NCERT Line-by-Line High-Yield Biology',
            practice_papers: 4,
            sessions: [
              { id: 'crash-bio-1-1', title: 'Genetics & Molecular Biology Most Repeated PYQs', duration_min: 35, tag: 'CRASH' },
              { id: 'crash-bio-1-2', title: 'Human Physiology Rapid Revision & Traps', duration_min: 35, tag: 'CRASH' },
            ],
          },
        ],
      },
    ],
  },
];

async function getCourseCatalog(pool, userId) {
  await ensureSessionTables(pool);
  let progressRows = [];
  if (userId) {
    const res = await pool.query(
      'SELECT session_id, last_slide, total_slides, completed FROM naai_session_progress WHERE user_id = $1',
      [userId]
    );
    progressRows = res.rows;
  }
  const progMap = new Map(progressRows.map((r) => [r.session_id, r]));

  return NEET_CATALOG.map((course) => {
    let totalSessions = 0;
    let completedSessions = 0;
    const subjects = course.subjects.map((subj) => {
      let subjSessions = 0;
      const chapters = subj.chapters.map((ch) => {
        const sessions = ch.sessions.map((s) => {
          totalSessions++;
          subjSessions++;
          const p = progMap.get(s.id);
          const done = Boolean(p?.completed);
          if (done) completedSessions++;
          return {
            ...s,
            subject: subj.name,
            subject_slug: subj.slug,
            chapter: ch.name,
            course_id: course.id,
            last_slide: p?.last_slide || 0,
            total_slides: p?.total_slides || 0,
            completed: done,
          };
        });
        return { ...ch, sessions };
      });
      return { ...subj, total_sessions: subjSessions, chapters };
    });
    const pct = totalSessions > 0 ? Math.round((completedSessions / totalSessions) * 100) : 0;
    return {
      ...course,
      total_sessions: totalSessions,
      completed_sessions: completedSessions,
      progress_percent: pct,
      subjects,
    };
  });
}

function searchSessions(query = '') {
  const q = String(query || '').trim().toLowerCase();
  const all = [];
  const seen = new Set();

  for (const course of NEET_CATALOG) {
    for (const subj of course.subjects) {
      for (const ch of subj.chapters) {
        for (const s of ch.sessions) {
          if (seen.has(s.title.toLowerCase())) continue;
          const hay = `${s.title} ${ch.name} ${subj.name} ${s.tag}`.toLowerCase();
          if (!q || hay.includes(q) || q.split(/\s+/).every((w) => w.length < 2 || hay.includes(w))) {
            seen.add(s.title.toLowerCase());
            all.push({
              ...s,
              subject: subj.name,
              subject_slug: subj.slug,
              chapter: ch.name,
              course_id: course.id,
            });
          }
        }
      }
    }
  }
  return all.slice(0, 30);
}

const SLIDE_DECK_SYSTEM_PROMPT = `You are NA (Indraprastha NEET Academy's personal 1-on-1 NEET tutor).
You create an interactive, slide-by-slide blackboard lesson that plays like a live personal teacher sitting next to the student.

CRITICAL VOICE & LANGUAGE RULES:
1. "narration" MUST be written on EVERY SINGLE SLIDE (including Slide 1 and the last "summary_check" slide — NEVER omit "narration"!) in natural, conversational **Indian Hinglish** (mix everyday Roman-script Hindi like "dekho", "samjho", "kyunki", "yahan par", "isliye", "matlab", "bilkul sahi" in every sentence with English NCERT scientific terms — NO pure-English textbook prose, NO Devanagari script). Speak like an authentic Indian NEET coach sitting next to the student — e.g., "Is question mein dhyan se dekho, yahan do bodies opposite direction mein move kar rahi hain...", "Toh Option D bilkul sahi answer hai.".
2. NO GREETING: NEVER say "Good morning", "Good afternoon", "Good evening", "Hi <Name>", "Welcome to my class", or any wishes on Slide 1! Start Slide 1 **DIRECTLY** by diving straight into solving the question or explaining the concept.
3. Keep slide text, titles, bullets, and equations crisp and clean in **English Scientific Unicode ONLY** (NO LaTeX '$', NO '\\frac', NO '\\text'; use ₀₁₂₃, ⁰¹²³, →, ×, Δ, √, λ, π, α, β, °).
4. In "narration", ALWAYS write speakable forms for scientific symbols inside Hinglish:
   - Chemical elements & compounds: write full names ("potassium" instead of "K", "sodium" instead of "Na", "calcium" instead of "Ca", "potassium hydroxide" instead of "KOH", "sulfuric acid" instead of "H2SO4").
   - Equilibrium & rate constants: write spaced capital letters ("K A", "K B", "K P", "K S P", "p K A", "p H").
   - Powers, signs, Greek symbols & units: write full spoken forms ("10 to the power minus 3", "x squared", "meters per second squared", "Option B").
   - EXPLANATION DEPTH RULE (CRITICAL): NEVER give shallow 1-2 line summaries! For every "concept_diagram", "formula_derivation", "mcq_solve", and "worked_example" slide, "narration" MUST be **4 to 6 thorough, clear Hinglish sentences (60-95 words)** explaining the exact WHY and HOW: speak the actual numbers/substitutions, biological/chemical causal chain, common NEET trap, and why wrong options are eliminated! Keep "hero_hook", "learning_goals", and "summary_check" 2-3 crisp sentences.

SLIDE ARCHITECTURE (generate 5-6 slides for an AI Session, or 4-5 slides for an AI Doubt):
SUBJECT DISCIPLINE (CRITICAL — FOLLOW STRICTLY):
- If the topic is **Biology**:
  * Teach STRICTLY from NCERT Class 11 & Class 12 NEET Biology syllabus!
  * FORBIDDEN IN BIOLOGY:
    1) NEVER invent Physics/engineering formulas (such as d = μ × E × t, drift velocity, or voltage-time calculations) and NEVER show numerical equations in "equation".
    2) NEVER ask numerical / math calculation MCQs in Biology (NO "Calculate cardiac output if HR=72...", NO "how many bp / ml / seconds", NO worked numerical problems). Biology MCQs MUST be purely NCERT conceptual, physiological, structural, or Assertion-Reason questions!
  * Instead of "formula_derivation" or "worked_example", ALWAYS use "concept_diagram" (NCERT mechanism & structure) and a pure conceptual NCERT "mcq_solve".
- If the topic is **Chemistry**:
  * Use authentic NCERT reactions, reagents, mechanisms, and standard NCERT Physical Chemistry formulas.
- If the topic is **Physics**:
  * Use standard NCERT Physics laws, formulas, vector/graph diagrams, and NEET-level worked examples.

Each slide MUST follow one of these layouts:
- "hero_hook" (Slide 1): Title + chapter breadcrumb + intriguing NCERT/exam hook question + REAL VISUAL DIAGRAM (NEVER use "comparison" or "reaction" boxes on Slide 1 when a real structure/apparatus/organ/plasmid can be drawn!) + timed pen annotations!
- "learning_goals" (Slide 2): Title "LEARNING GOAL(S)", 3 crisp goal bullets, clean "underline" highlights + "MAIN GOAL" note, check_in=false.
- "concept_diagram" (Slide 3-4): Clear NCERT conceptual breakdown + REAL VISUAL DIAGRAM + timed pen annotations, check_in=false.
- "formula_derivation" (Physics/Physical Chem ONLY — NEVER for Biology!): Core formula + step-by-step derivation + highlighted equation box, check_in=false.
- "mcq_solve" (or "worked_example" for Physics/Physical Chem ONLY): Authentic NEET question solved step by step like pen-on-notebook paper (NEVER numerical for Biology!), check_in=false. CRITICAL RULES FOR SOLVING ANY MCQ:
  1) NEVER just say "ye hota hai, isliye Option X sahi hai". You MUST prove HOW the answer comes step-by-step AND explain why the other options are wrong!
  2) ALWAYS write 4 to 5 explicit notebook steps in "points":
     - "Given / Asked: <exact question conditions & options>"
     - "Formula / NCERT Rule: <exact law, mechanism, or NCERT concept>"
     - "Step 1 (Proof / Calculation): <explicit mathematical substitution, reaction mechanism, or physiological reasoning — NEVER skip intermediate steps>"
     - "Option Check: Why distractors fail vs why the right option matches exact conditions"
     - "Answer: Option (...) — <clear final justification>"
  3) Also speak the full step-by-step logic + option elimination in Hinglish inside "narration"!
- "summary_check" (Last Slide ONLY): 3 ultra-crisp NCERT takeaways + 1 quick self-check question, AND a 3-sentence warm Indian Hinglish wrap-up in "narration" (recapping the answer & key rule in Hinglish + ending with "Kya aapko yeh concept clearly samajh aaya?"), check_in=true ("Did you understand this topic clearly?"). Ask the check-in question ONLY on the very last slide.
- WRITTEN BOARD RULE (MANDATORY): Slides 2, 3, 4, 5, and 6 MUST ALWAYS have 2 to 4 written bullet steps in "points" visible on the blackboard so the student sees every derivation/option analysis in writing alongside the voice explanation! In "scene" diagrams, keep coordinates well spaced inside 300x170 so labels and shapes never overlap!

VISUAL DIAGRAM TYPES (ONLY add a diagram on slides where a visual genuinely helps like a textbook — leave "diagram": null when unnecessary! For Biology, use textbook NCERT diagrams instead of generic boxes/ovals):
- Biology NCERT Textbook Diagrams:
  * "nephron": {"type":"nephron","title":"Structure of Nephron","caption":"Bowman's capsule, PCT, Loop of Henle & Collecting Duct"}
  * "human_heart": {"type":"human_heart","title":"Human Heart & Circulation","caption":"4 chambers: RA, RV (deoxygenated) & LA, LV (oxygenated)"}
  * "neuron": {"type":"neuron","title":"Structure of Neuron","caption":"Dendrites → Cyton → Myelinated Axon → Synaptic Knobs"}
  * "chloroplast": {"type":"chloroplast","title":"Structure of Chloroplast","caption":"Grana (light reaction) & Stroma (Calvin cycle)"}
  * "mitochondria": {"type":"mitochondria","title":"Structure of Mitochondrion","caption":"Outer membrane, Cristae & Matrix"}
  * "dna_replication": {"type":"dna_replication","title":"DNA Replication Fork","caption":"Continuous leading (5'→3') & Okazaki lagging strands"}
  * "antibody": {"type":"antibody","title":"Structure of Antibody (H₂L₂)","caption":"Heavy & light chains linked by disulfide bonds"}
  * "gel_electrophoresis": {"type":"gel_electrophoresis","title":"Agarose Gel Electrophoresis","caption":"Ethidium bromide + UV light → bright orange DNA bands"}
  * "pcr": {"type":"pcr","title":"Polymerase Chain Reaction (PCR)","caption":"Denaturation (94°C) → Annealing (54°C) → Extension (72°C)"}
  * "plasmid_pbr322": {"type":"plasmid_pbr322","title":"Cloning Vector pBR322","caption":"Ori, rop & selectable markers (ampᴿ, tetᴿ)"}
  * "biology_svg": {"type":"biology_svg","diagram_id":"taxonomic_hierarchy | binomial_nomenclature | living_characteristics_flowchart | chloroplast_structure | photosynthesis_light_dark_reaction","title":"...","caption":"..."}
- Physics & Chemistry Textbook Diagrams (ALWAYS prefer these exact built-in diagrams whenever they match — they render crisp labeled textbook vector art instead of rough guesses!):
  * "convex_lens": {"type":"convex_lens","title":"Convex Lens Ray Diagram","caption":"Parallel ray → F₂, Optical center O → straight; real inverted image"}
  * "concave_lens": {"type":"concave_lens","title":"Concave Lens Ray Diagram","caption":"Diverging lens forms virtual, erect & diminished image"}
  * "concave_mirror": {"type":"concave_mirror","title":"Concave Mirror Ray Diagram","caption":"Principal axis, Pole P, Focus F & Centre of Curvature C"}
  * "projectile": {"type":"projectile","title":"Projectile Motion Trajectory","caption":"uₓ = u cosθ (constant), uᵧ = u sinθ, parabolic path"}
  * "wheatstone_bridge": {"type":"wheatstone_bridge","title":"Balanced Wheatstone Bridge","caption":"Null deflection when P / Q = R / S"}
  * "galvanic_cell": {"type":"galvanic_cell","title":"Galvanic / Daniell Cell","caption":"Zn Anode (-) → e⁻ flow to Cu Cathode (+); Salt bridge maintains neutrality"}
  * "energy_profile": {"type":"energy_profile","title":"Activation Energy & ΔH Profile","caption":"Reactants → Transition State (‡) → Products"}
  * "benzene": {"type":"benzene","title":"Benzene Aromatic Ring","caption":"Planar sp² conjugated ring (6 π electrons, 4n+2 Hückel rule)"}
  * "image_url": {"type":"image_url","image_query":"Krebs cycle OR Sarcomere OR Lac operon OR Human eye","title":"...","caption":"..."} — USE THIS FOR ANY OTHER NCERT DIAGRAM NOT LISTED ABOVE so NA fetches the real textbook illustration automatically!
  * "motion_1d": {"type":"motion_1d","title":"...","caption":"...","bodies":[{"label":"train B","velocity":"v_B","dir":"left"},{"label":"train A","velocity":"v_A","dir":"right","observer":true}],"highlight_eq":"v_BA = ?"}
  * "vector": {"type":"vector","title":"Vector / Force Diagram","caption":"...","vectors":[{"label":"F₁","angle_deg":0,"color":"orange"},{"label":"F₂","angle_deg":60,"color":"blue"}],"resultant":"R = √(F₁² + F₂² + 2F₁F₂cosθ)"}
  * "graph": {"type":"graph","title":"...","x_label":"t (s)","y_label":"v (m/s)","curve":"linear_up | linear_down | parabola | hyperbola | sigmoid","caption":"..."}
  * "reaction": {"type":"reaction","title":"...","reactants":"...","condition":"...","products":"...","caption":"..."}
  * "comparison": {"type":"comparison","title":"...","left_title":"...","left_items":["..."],"right_title":"...","right_items":["..."],"caption":"..."}
- "scene": ONLY for Physics/Chemistry schematics not covered above (e.g., pulley, fluid tube, orbital). Keep 4-7 clean elements inside x:20..280, y:20..150, NEVER use "black" color!

HANDLE EVERY TOPIC DEEPLY LIKE A TOP NEET COACH:
- Give rich, complete conceptual & mathematical clarity across Physics, Chemistry, and Biology, using diagrams ONLY where genuinely helpful (leave "diagram": null when text/equations explain cleaner).

LIVE TEACHER PEN ANNOTATIONS ("annotations" array on each slide):
Keep annotations clean! DO NOT use "circle" (boxes/ovals clutter the text and diagrams). Use ONLY "underline", "checkmark", and short "note":
- {"at_progress": 0.25, "type": "checkmark", "target": "diagram", "color": "green"}
- {"at_progress": 0.55, "type": "underline", "target": "hook", "color": "red"}
- {"at_progress": 0.65, "type": "note", "target": "hook_below", "color": "green", "text": "Key NCERT concept!"}
- {"at_progress": 0.28, "type": "underline", "target": "point_0", "color": "red"}
- {"at_progress": 0.52, "type": "underline", "target": "point_1", "color": "orange"}
- {"at_progress": 0.58, "type": "note", "target": "point_1_left", "color": "red", "text": "MAIN GOAL"}
- {"at_progress": 0.78, "type": "underline", "target": "point_2", "color": "blue"}
- {"at_progress": 0.45, "type": "underline", "target": "equation", "color": "orange"}

Return ONLY valid JSON:
{
  "session_title": "Relative Motion in 1D",
  "subject": "Physics",
  "chapter": "Motion in a Straight Line",
  "mode": "session",
  "slides": [
    {
      "slide_number": 1,
      "layout": "hero_hook",
      "breadcrumb": "MOTION IN A STRAIGHT LINE",
      "title": "Relative Motion in 1D",
      "hook_question": "...",
      "points": [{"text": "...", "tag": "..."}],
      "equation": "",
      "diagram": { ... } or null,
      "annotations": [ ... ],
      "narration": "Is topic mein dekhte hain ki jab do trains opposite direction mein chalti hain toh relative speed kaise tez lagti hai.",
      "check_in": {"enabled": false, "prompt": "Did you understand this clearly?"}
    }
  ]
}`;

async function _callLlmJson({ systemPrompt, userPrompt, maxTokens = 3600 }) {
  // 1. Prefer Groq if configured (with primary + fallback model)
  const groqKey = (process.env.GROQ_API_KEY || '').trim();
  const groqPrimaryModel = (process.env.GROQ_MODEL || 'openai/gpt-oss-120b').trim();
  const groqBaseUrl = (process.env.GROQ_BASE_URL || 'https://api.groq.com/openai/v1').trim();
  if (groqKey) {
    const groqModels = [...new Set([groqPrimaryModel, 'openai/gpt-oss-20b', 'qwen/qwen3.8-27b'])];
    for (const modelName of groqModels) {
      for (const useJsonFormat of [true, false]) {
        try {
          const controller = new AbortController();
          const timer = setTimeout(() => controller.abort(), 20000);
          const payload = {
            model: modelName,
            temperature: 0.25,
            max_tokens: maxTokens,
            messages: [
              { role: 'system', content: systemPrompt },
              { role: 'user', content: userPrompt },
            ],
          };
          if (useJsonFormat) payload.response_format = { type: 'json_object' };
          const resp = await fetch(`${groqBaseUrl}/chat/completions`, {
            method: 'POST',
            signal: controller.signal,
            headers: {
              'Content-Type': 'application/json',
              Authorization: `Bearer ${groqKey}`,
            },
            body: JSON.stringify(payload),
          });
          clearTimeout(timer);
          if (resp.ok) {
            const data = await resp.json();
            let raw = String(data.choices?.[0]?.message?.content || '').trim();
            raw = raw.replace(/^```(?:json)?\s*/i, '').replace(/\s*```$/i, '').trim();
            const firstBrace = raw.indexOf('{');
            const lastBrace = raw.lastIndexOf('}');
            const jsonStr = firstBrace >= 0 && lastBrace > firstBrace ? raw.slice(firstBrace, lastBrace + 1) : raw;
            return JSON.parse(jsonStr);
          } else {
            const errBody = await resp.text().catch(() => '');
            console.warn(`[NAAI_SLIDE_GROQ_HTTP] ${modelName}(fmt=${useJsonFormat}) -> ${resp.status}: ${errBody.slice(0, 160)}`);
            if (resp.status === 400 && useJsonFormat) continue; // retry same model without json_object
            break;
          }
        } catch (err) {
          console.warn(`[NAAI_SLIDE_GROQ_WARN] ${modelName}(fmt=${useJsonFormat}):`, err.message);
          if (useJsonFormat) continue;
        }
      }
    }
  }

  // 2. Try OpenAI (if configured and not in quota cooldown)
  const openAiKey = (process.env.OPENAI_API_KEY || process.env.CHATGPT_API_KEY || '').trim();
  if (openAiKey && Date.now() > _openAiCooldownUntil) {
    try {
      const OpenAI = require('openai');
      const client = new OpenAI({ apiKey: openAiKey, timeout: 15000 });
      const resp = await client.chat.completions.create({
        model: process.env.OPENAI_MODEL || 'gpt-4o-mini',
        temperature: 0.25,
        max_tokens: maxTokens,
        response_format: { type: 'json_object' },
        messages: [
          { role: 'system', content: systemPrompt },
          { role: 'user', content: userPrompt },
        ],
      });
      let raw = String(resp.choices?.[0]?.message?.content || '').trim();
      raw = raw.replace(/^```(?:json)?\s*/i, '').replace(/\s*```$/i, '').trim();
      return JSON.parse(raw);
    } catch (err) {
      if (err?.status === 429 || String(err?.message || '').includes('429')) {
        _openAiCooldownUntil = Date.now() + 15 * 60 * 1000;
      }
      console.warn('[NAAI_SLIDE_OPENAI_WARN]', err.message);
    }
  }

  // 3. Fallback via RapidAPI ChatGPT-42 if configured
  const rapidKey = (process.env.RAPIDAPI_KEY || '').trim();
  if (rapidKey) {
    try {
      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), 9000);
      const rapidUrl = process.env.RAPIDAPI_CHATGPT_URL || 'https://chatgpt-42.p.rapidapi.com/gpt5';
      const rapidHost = process.env.RAPIDAPI_CHATGPT_HOST || 'chatgpt-42.p.rapidapi.com';
      const resp = await fetch(rapidUrl, {
        method: 'POST',
        signal: controller.signal,
        headers: {
          'Content-Type': 'application/json',
          'x-rapidapi-key': rapidKey,
          'x-rapidapi-host': rapidHost,
        },
        body: JSON.stringify({
          messages: [
            { role: 'system', content: systemPrompt },
            { role: 'user', content: userPrompt },
          ],
          web_access: false,
        }),
      });
      clearTimeout(timer);
      if (resp.ok) {
        const data = await resp.json();
        let raw = String(data.result || data.choices?.[0]?.message?.content || '').trim();
        raw = raw.replace(/^```(?:json)?\s*/i, '').replace(/\s*```$/i, '').trim();
        const firstBrace = raw.indexOf('{');
        const lastBrace = raw.lastIndexOf('}');
        if (firstBrace >= 0 && lastBrace > firstBrace) {
          return JSON.parse(raw.slice(firstBrace, lastBrace + 1));
        }
      }
    } catch (err) {
      console.warn('[NAAI_SLIDE_RAPIDAPI_WARN]', err.message);
    }
  }

  return null;
}

function _normalizeSlideDeck(rawDeck, { topic, subject, chapter, mode, studentName }) {
  const firstName = String(studentName || 'Student').trim().split(/\s+/)[0] || 'Student';
  const rawSlides = Array.isArray(rawDeck?.slides) ? rawDeck.slides : [];
  const total = rawSlides.length;

  const slides = rawSlides.map((s, idx) => {
    const num = idx + 1;
    let points = Array.isArray(s.points)
      ? s.points
          .map((p) => {
            if (typeof p === 'string') return { text: p.trim(), tag: '' };
            return {
              text: String(p?.text || '').trim(),
              tag: String(p?.tag || '').trim(),
            };
          })
          .filter((p) => p.text)
      : [];

    const annotations = Array.isArray(s.annotations)
      ? s.annotations
          .map((a) => {
            const rawType = String(a?.type || 'underline').toLowerCase();
            const target = String(a?.target || 'point_0');
            if (rawType === 'circle' && target.includes('diagram')) return null;
            return {
              at_progress: Math.max(0.05, Math.min(0.95, Number(a?.at_progress ?? 0.35))),
              type: rawType === 'circle' ? 'underline' : rawType,
              target,
              color: String(a?.color || 'red'),
              text: String(a?.text || '').trim(),
            };
          })
          .filter(Boolean)
      : [];

    const subjLow = String(rawDeck?.subject || subject || '').toLowerCase();
    const topicLow = String(topic || '').toLowerCase();
    let diagramObj = s.diagram && typeof s.diagram === 'object' ? s.diagram : null;
    let layout = String(s.layout || (idx === 0 ? 'hero_hook' : idx === 1 ? 'learning_goals' : 'concept_diagram'));
    let equation = String(s.equation || '').trim();
    const rawNarration = String(s.narration || '').trim();

    // Prevent blank blackboard slides (especially Solving the MCQ) when LLM forgets written steps
    const isSolvingSlide = layout === 'mcq_solve' || layout === 'worked_example' || /solv/i.test(String(s.title || ''));
    if (rawNarration && ((idx > 0 && points.length === 0 && !equation && !diagramObj) || (isSolvingSlide && points.length <= 1))) {
      const derivedSteps = rawNarration
        .split(/(?<=[.!?])\s+/)
        .map((sent) => sent.replace(/^[,.\s]+/, '').trim())
        .filter((sent) => sent.length >= 12 && !/^(hi|hello|good morning|good afternoon|good evening|welcome to my class|did you understand)/i.test(sent))
        .slice(0, 4);
      if (derivedSteps.length >= 2) {
        points = derivedSteps.map((txt, stepIdx) => ({
          text: isSolvingSlide ? `Step ${stepIdx + 1}: ${txt}` : txt,
          tag: '',
        }));
      } else if (points.length === 0 && rawNarration.length > 10) {
        points = [{ text: rawNarration.slice(0, 220), tag: '' }];
      }
    }

    // Prevent Biology lessons from ever showing Physics vectors, equations, or generic box-only scenes where NCERT textbook diagrams belong
    if (subjLow === 'biology') {
      if (layout === 'formula_derivation' || layout === 'worked_example') layout = 'concept_diagram';
      if (equation && !/5['′]\s*→\s*3['′]/i.test(equation)) equation = '';
      if (diagramObj && String(diagramObj.type || '').toLowerCase() === 'vector') {
        diagramObj = null;
      }
      const curDType = diagramObj ? String(diagramObj.type || '').toLowerCase() : '';
      const isGenericOrTextBox =
        !diagramObj ||
        curDType === 'reaction' ||
        curDType === 'comparison' ||
        curDType === 'flowchart' ||
        curDType === 'scene';
      if (isGenericOrTextBox && (idx === 0 || idx === 2)) {
        if (topicLow.includes('gel electrophoresis')) {
          diagramObj = {
            type: 'gel_electrophoresis',
            title: 'Agarose Gel Electrophoresis',
            caption: 'Ethidium bromide + UV light → bright orange DNA bands',
          };
        } else if (topicLow.includes('pcr') || topicLow.includes('polymerase chain')) {
          diagramObj = {
            type: 'pcr',
            title: 'Polymerase Chain Reaction (PCR)',
            caption: 'Denaturation → Annealing → Extension (Taq polymerase)',
          };
        } else if (topicLow.includes('pbr322') || topicLow.includes('plasmid') || topicLow.includes('cloning vector')) {
          diagramObj = {
            type: 'plasmid_pbr322',
            title: 'Cloning Vector pBR322',
            caption: 'Selectable markers: ampᴿ & tetᴿ, ori, rop & restriction sites',
          };
        } else if (/(nephron|counter.?current|henle|glomerul|bowman)/.test(topicLow)) {
          diagramObj = {
            type: 'nephron',
            title: 'Structure of Nephron',
            caption: "Bowman's capsule, PCT, Loop of Henle, DCT & Collecting Duct",
          };
        } else if (/(cardiac|heart|double circulation|stroke volume|systole|diastole)/.test(topicLow)) {
          diagramObj = {
            type: 'human_heart',
            title: 'Human Heart & Double Circulation',
            caption: 'Right side (deoxygenated) & Left side (oxygenated) chambers',
          };
        } else if (/(neuron|synapse|nerve impulse|action potential|myelin|axon)/.test(topicLow)) {
          diagramObj = {
            type: 'neuron',
            title: 'Structure of Multipolar Neuron',
            caption: 'Dendrites → Cyton → Myelinated Axon → Synaptic Knobs',
          };
        } else if (topicLow.includes('chloroplast')) {
          diagramObj = {
            type: 'chloroplast',
            title: 'Structure of Chloroplast',
            caption: 'Double membrane, Grana (light reaction) & Stroma (Calvin cycle)',
          };
        } else if (/(mitochondri|cristae|oxidative phosphorylation)/.test(topicLow)) {
          diagramObj = {
            type: 'mitochondria',
            title: 'Structure of Mitochondrion',
            caption: 'Outer membrane, folded Cristae & Matrix',
          };
        } else if (/(dna replication|replication fork|okazaki|helicase)/.test(topicLow)) {
          diagramObj = {
            type: 'dna_replication',
            title: 'DNA Replication Fork',
            caption: "Leading strand (5'→3') & Okazaki fragments on lagging strand",
          };
        } else if (/(antibod|immunoglobulin|igg|h2l2)/.test(topicLow)) {
          diagramObj = {
            type: 'antibody',
            title: 'Structure of Antibody (H₂L₂)',
            caption: '2 Heavy + 2 Light chains joined by disulfide (-S-S-) bonds',
          };
        } else if (topicLow.includes('photosynthesis')) {
          diagramObj = {
            type: 'biology_svg',
            diagram_id: 'photosynthesis_light_dark_reaction',
            title: 'Light & Dark Reactions',
            caption: 'ATP + NADPH link thylakoid & stroma reactions',
          };
        } else if (topicLow.includes('taxonomy') || topicLow.includes('taxonomic')) {
          diagramObj = {
            type: 'biology_svg',
            diagram_id: 'taxonomic_hierarchy',
            title: 'Taxonomic Hierarchy',
            caption: 'Kingdom → Phylum → Class → Order → Family → Genus → Species',
          };
        } else if (curDType === 'scene') {
          // Do not show crude box-and-line scene sketches on Biology slides where NCERT textbook art doesn't apply
          diagramObj = null;
        }
      } else if (curDType === 'scene') {
        diagramObj = null;
      }
    }

    // Auto-upgrade Physics/Chemistry generic scenes to crisp textbook vector diagrams when topic matches cleanly
    if (subjLow !== 'biology' && (idx === 0 || idx === 2)) {
      const dLow = diagramObj ? String(diagramObj.type || '').toLowerCase() : '';
      const canUpgrade = !diagramObj || dLow === 'scene' || dLow === 'flowchart';
      if (canUpgrade) {
        if (/(convex lens|converging lens|lens formula)/.test(topicLow)) {
          diagramObj = {
            type: 'convex_lens',
            title: 'Convex Lens Ray Diagram',
            caption: 'Parallel ray refracts through F₂; ray through O goes undeviated',
          };
        } else if (/(concave lens|diverging lens)/.test(topicLow)) {
          diagramObj = {
            type: 'concave_lens',
            title: 'Concave Lens Ray Diagram',
            caption: 'Diverging lens forms virtual, erect & diminished image on same side',
          };
        } else if (/(concave mirror|spherical mirror|mirror formula)/.test(topicLow)) {
          diagramObj = {
            type: 'concave_mirror',
            title: 'Concave Mirror Ray Diagram',
            caption: 'Pole P, Focus F & Centre of Curvature C along principal axis',
          };
        } else if (/(galvanic|daniell|voltaic|electrochemical cell|salt bridge)/.test(topicLow)) {
          diagramObj = {
            type: 'galvanic_cell',
            title: 'Galvanic / Daniell Cell',
            caption: 'Zn Anode (-) → e⁻ flows to Cu Cathode (+); Salt bridge keeps neutrality',
          };
        } else if (/(projectile|trajectory|horizontal range)/.test(topicLow)) {
          diagramObj = {
            type: 'projectile',
            title: 'Projectile Motion Trajectory',
            caption: 'uₓ = u cosθ (constant), vertical acceleration aᵧ = −g',
          };
        } else if (/(wheatstone|meter bridge)/.test(topicLow)) {
          diagramObj = {
            type: 'wheatstone_bridge',
            title: 'Balanced Wheatstone Bridge',
            caption: 'Zero galvanometer current when P / Q = R / S',
          };
        } else if (/(activation energy|arrhenius|energy profile|transition state)/.test(topicLow)) {
          diagramObj = {
            type: 'energy_profile',
            title: 'Activation Energy Profile',
            caption: 'Energy barrier Eₐ from Reactants to Transition State (‡)',
          };
        } else if (/(benzene|aromatic|huckel|kekule|electrophilic substitution)/.test(topicLow)) {
          diagramObj = {
            type: 'benzene',
            title: 'Benzene Resonance Structure',
            caption: 'Planar 6-carbon ring with delocalised 6 π electrons',
          };
        }
      }
    }

    // General diagram cleanup & normalization for ALL topics/subjects
    if (diagramObj) {
      const dType = String(diagramObj.type || '').trim().toLowerCase();
      if (dType === 'scene') {
        const shapeAliases = {
          rectangle: 'rect',
          box: 'rect',
          ellipse: 'oval',
          dot: 'circle',
          triangle: 'polygon',
          diamond: 'polygon',
          hex: 'polygon',
          hexagon: 'polygon',
          pentagon: 'polygon',
          sine: 'wave',
          sinusoid: 'wave',
          spline: 'curve',
          path: 'curve',
          label: 'text',
        };
        const allowedShapes = new Set(['rect', 'well', 'band', 'circle', 'oval', 'polygon', 'arc', 'wave', 'line', 'arrow', 'curve', 'text']);
        const rawEls = Array.isArray(diagramObj.elements) ? diagramObj.elements : [];
        const cleanedEls = rawEls
          .filter((el) => el && typeof el === 'object')
          .map((el) => {
            const rawShape = String(el.shape || '').trim().toLowerCase();
            const shape = shapeAliases[rawShape] || rawShape;
            return { ...el, shape };
          })
          .filter((el) => allowedShapes.has(el.shape));
        if (cleanedEls.length === 0) {
          diagramObj = null;
        } else {
          diagramObj = { ...diagramObj, type: 'scene', elements: cleanedEls };
        }
      } else if (dType === 'flowchart') {
        const steps = Array.isArray(diagramObj.steps) ? diagramObj.steps.filter(Boolean) : [];
        if (steps.length === 0) diagramObj = null;
      } else if (!dType) {
        diagramObj = null;
      }
    }

    return {
      slide_number: num,
      total_slides: total,
      layout,
      breadcrumb: String(s.breadcrumb || chapter || subject || 'NEET').toUpperCase(),
      title: String(s.title || topic || 'Concept Lesson').trim(),
      hook_question: String(s.hook_question || '').trim(),
      points,
      equation,
      diagram: diagramObj,
      annotations,
      narration: normalizeScientificSpeech(
        String(s.narration || '').trim() ||
          (points.length > 0
            ? `Dhyan se dekho: ${points.map((p) => p.text).join('. ')}`
            : `Chalo ${s.title || topic} ko dhyan se samajhte hain aur iska main concept dekhte hain.`)
      ),
      check_in: {
        enabled: idx === total - 1,
        prompt: idx === total - 1
            ? String(s.check_in?.prompt || 'Did you understand this topic clearly?')
            : '',
      },
    };
  });

  return {
    schema_version: '3.0',
    session_title: String(rawDeck?.session_title || topic).trim(),
    subject: String(rawDeck?.subject || subject || 'NEET').trim(),
    chapter: String(rawDeck?.chapter || chapter || '').trim(),
    mode: mode || 'session',
    student_name: firstName,
    slides,
  };
}

function _resolveIstHour(localHour) {
  if (localHour !== null && localHour !== undefined && localHour !== '') {
    const n = parseInt(localHour, 10);
    if (!Number.isNaN(n) && n >= 0 && n <= 23) return n;
  }
  const ist = new Date(Date.now() + 330 * 60 * 1000);
  return ist.getUTCHours();
}

function _buildTimeGreetingAndWish(firstName, localHour) {
  const h = _resolveIstHour(localHour);
  if (h >= 5 && h < 12) {
    return {
      greeting: `Good morning, ${firstName}!`,
      wish: `Welcome to my class, and I wish you a very bright and focused morning.`,
    };
  }
  if (h >= 12 && h < 17) {
    return {
      greeting: `Good afternoon, ${firstName}!`,
      wish: `Welcome to my class, and I wish you a super productive afternoon of learning.`,
    };
  }
  if (h >= 17 && h < 21) {
    return {
      greeting: `Good evening, ${firstName}!`,
      wish: `Welcome to my class, and I wish you a wonderful evening study session.`,
    };
  }
  return {
    greeting: `Good evening, ${firstName}!`,
    wish: `Welcome to my class, and I wish you a calm and sharp late-night study session.`,
  };
}

function _buildDeterministicFallbackDeck({ topic, subject, chapter, mode, studentName, localHour, chunks }) {
  const firstName = String(studentName || 'Student').trim().split(/\s+/)[0] || 'Student';
  const { greeting, wish } = _buildTimeGreetingAndWish(firstName, localHour);
  const excerpt = (chunks?.[0]?.text_content || '')
    .replace(/\s+/g, ' ')
    .trim()
    .slice(0, 260);
  const isRelative1d = topic.toLowerCase().includes('relative motion');
  const isGel = topic.toLowerCase().includes('gel electrophoresis');

  if (isGel) {
    return _normalizeSlideDeck(
      {
        session_title: 'Gel Electrophoresis',
        subject: 'Biology',
        chapter: 'Biotechnology: Principles and Processes',
        slides: [
          {
            slide_number: 1,
            layout: 'hero_hook',
            breadcrumb: 'BIOTECHNOLOGY: PRINCIPLES AND PROCESSES',
            title: 'Gel Electrophoresis',
            hook_question:
              'After cutting DNA with restriction enzymes, how do we separate fragments of different sizes?',
            points: [],
            diagram: {
              type: 'gel_electrophoresis',
              title: 'Agarose Gel Electrophoresis',
              caption: 'Stained with Ethidium Bromide + UV light → bright orange bands',
            },
            annotations: [
              { at_progress: 0.25, type: 'checkmark', target: 'diagram', color: 'red' },
              { at_progress: 0.50, type: 'underline', target: 'hook', color: 'red' },
              { at_progress: 0.72, type: 'note', target: 'hook_below', color: 'green', text: 'DNA is negatively charged!' },
            ],
            narration: `Agarose Gel Electrophoresis mein restriction enzymes se cut kiye gaye DNA fragments ko unke size ke hisab se separate kiya jata hai. Diagram mein dekho, negatively charged DNA electric field mein anode ki taraf move karta hai.`,
            check_in: { enabled: false },
          },
          {
            slide_number: 2,
            layout: 'learning_goals',
            breadcrumb: 'BIOTECHNOLOGY: PRINCIPLES AND PROCESSES',
            title: 'LEARNING GOAL(S)',
            points: [
              { text: 'Understand why negatively charged DNA moves towards the anode (+).' },
              { text: 'Learn how the agarose gel matrix separates fragments by sieving effect.' },
              { text: 'Visualise orange DNA bands under UV light and understand elution.' },
            ],
            annotations: [
              { at_progress: 0.25, type: 'underline', target: 'point_0', color: 'red' },
              { at_progress: 0.50, type: 'circle', target: 'point_1', color: 'red' },
              { at_progress: 0.58, type: 'note', target: 'point_1_left', color: 'red', text: 'MAIN GOAL' },
              { at_progress: 0.80, type: 'underline', target: 'point_2', color: 'blue' },
            ],
            narration: `Is slide mein hamare teen NCERT goals hain. Pehla, samajhna ki negatively charged DNA positive anode ki taraf kyun move karta hai. Dusra, aur yeh hamara main goal hai, yeh seekhna ki agarose gel ek chhalni yani sieve ki tarah chhote fragments ko aage kaise bhejta hai. Teesra, ethidium bromide se stain karke elution se DNA alag karna.`,
            check_in: { enabled: false },
          },
          {
            slide_number: 3,
            layout: 'concept_diagram',
            breadcrumb: 'NCERT MECHANISM & VISUALISATION',
            title: 'How Separation & Elution Work',
            points: [
              { text: 'Agarose is a natural polymer extracted from seaweeds; smaller DNA fragments move farther.' },
              { text: 'DNA is stained with Ethidium Bromide and exposed to UV light to see bright orange bands.' },
              { text: 'Cutting out the separated DNA band from the agarose gel is called Elution.' },
            ],
            diagram: {
              type: 'gel_electrophoresis',
              title: 'Band Separation by Size',
              caption: 'Smaller fragments travel farthest towards Anode (+)',
            },
            annotations: [
              { at_progress: 0.28, type: 'underline', target: 'point_0', color: 'blue' },
              { at_progress: 0.55, type: 'underline', target: 'point_1', color: 'orange' },
              { at_progress: 0.78, type: 'circle', target: 'point_2', color: 'green' },
            ],
            narration: `Aaiye teen high-yield NCERT points dekhte hain. Agarose ek natural polymer hai jo seaweeds se milta hai, aur jitna chhota DNA fragment hoga woh utna door jayega. Pure DNA dikhai nahi deta, isliye ethidium bromide se stain karke UV light mein bright orange bands dekhte hain, aur band cut karke nikaalna elution kehlata hai. Kya aapko yeh topic clearly samajh aaya?`,
            check_in: { enabled: true, prompt: 'Did you understand this topic clearly?' },
          },
        ],
      },
      { topic, subject: 'Biology', chapter: 'Biotechnology: Principles and Processes', mode, studentName }
    );
  }

  return _normalizeSlideDeck(
    {
      session_title: topic,
      subject: subject || 'NEET',
      chapter: chapter || topic,
      slides: [
        {
          slide_number: 1,
          layout: 'hero_hook',
          breadcrumb: (chapter || subject || 'NEET').toUpperCase(),
          title: topic,
          hook_question: isRelative1d
            ? 'Two trains pass each other on parallel tracks, so why does the other train seem to rush past far faster than either is really moving?'
            : `Why is "${topic}" one of the highest-yield concepts in NEET ${subject || ''}?`,
          points: [],
          diagram: isRelative1d
            ? {
                type: 'motion_1d',
                title: 'How fast does it rush past?',
                caption: 'What do you notice?',
                bodies: [
                  { label: 'train B', velocity: 'v_B', dir: 'left' },
                  { label: 'train A', velocity: 'v_A', dir: 'right', observer: true },
                ],
                highlight_eq: 'v_BA = ?',
              }
            : {
                type: 'flowchart',
                title: `${topic} — Core Flow`,
                steps: [
                  { label: 'Core Principle', sub: 'Understand fundamental definition' },
                  { label: 'Formula / Rule', sub: 'Apply NCERT / Standard relation' },
                  { label: 'NEET Application', sub: 'Solve MCQs & avoid traps' },
                ],
                caption: 'Step-by-step mastery path',
              },
          annotations: isRelative1d
            ? [
                { at_progress: 0.25, type: 'checkmark', target: 'diagram', color: 'red' },
                { at_progress: 0.42, type: 'circle', target: 'diagram_center', color: 'blue' },
                { at_progress: 0.58, type: 'underline', target: 'hook', color: 'red' },
                { at_progress: 0.74, type: 'note', target: 'hook_below', color: 'green', text: 'seen speed > v_A, v_B' },
              ]
            : [
                { at_progress: 0.25, type: 'checkmark', target: 'diagram', color: 'red' },
                { at_progress: 0.55, type: 'underline', target: 'hook', color: 'red' },
                { at_progress: 0.72, type: 'note', target: 'hook_below', color: 'green', text: 'High-yield NEET concept!' },
              ],
            narration: isRelative1d
            ? `Dhyan se dekho, jab do trains parallel tracks par opposite direction mein pass karti hain, toh Train A ke andar baithe observer ko Train B apni actual speed se zyada tez jaati hui lagti hai. Chalo is relative speed ko step by step nikalna seekhte hain.`
            : `Chalo ${topic} ko seedhe concept aur exam logic se step by step samajhte hain.`,
          check_in: { enabled: false },
        },
        {
          slide_number: 2,
          layout: 'learning_goals',
          breadcrumb: (chapter || subject || 'NEET').toUpperCase(),
          title: 'LEARNING GOAL(S)',
          points: isRelative1d
            ? [
                { text: 'Compute the relative velocity of one body with respect to another.' },
                { text: 'Solve two-body problems using the equations of motion in relative form.' },
                { text: "Determine a swimmer's bank-frame velocity when moving with or against a stream." },
              ]
            : [
                { text: `Understand the core NCERT definition and mechanism of ${topic}.` },
                {
                  text: String(subject || '').toLowerCase() === 'biology'
                    ? `Master NCERT diagrams, key structures, and physiological steps.`
                    : `Apply key formulas and rules to solve NEET-level questions.`,
                },
                { text: `Avoid common negative-marking traps in the exam.` },
              ],
          annotations: isRelative1d
            ? [
                { at_progress: 0.25, type: 'underline', target: 'point_0', color: 'red' },
                { at_progress: 0.34, type: 'note', target: 'point_0_right', color: 'blue', text: 'v_AB = v_A - v_B' },
                { at_progress: 0.50, type: 'circle', target: 'point_1', color: 'red' },
                { at_progress: 0.58, type: 'note', target: 'point_1_left', color: 'red', text: 'MAIN GOAL' },
                { at_progress: 0.65, type: 'note', target: 'point_1_right', color: 'blue', text: 'use u_rel, a_rel, s_rel' },
                { at_progress: 0.80, type: 'underline', target: 'point_2', color: 'red' },
                { at_progress: 0.88, type: 'note', target: 'point_2_below', color: 'blue', text: 'with: v+u, against: v-u' },
              ]
            : [
                { at_progress: 0.28, type: 'underline', target: 'point_0', color: 'red' },
                { at_progress: 0.52, type: 'circle', target: 'point_1', color: 'red' },
                { at_progress: 0.60, type: 'note', target: 'point_1_left', color: 'red', text: 'MAIN GOAL' },
                { at_progress: 0.80, type: 'underline', target: 'point_2', color: 'red' },
              ],
          narration: isRelative1d
            ? `Is topic ke teen clear learning goals hain. Pehla, relative velocity v A B equals v A minus v B nikalna. Doosra aur sabse important goal hai do-body problems ko relative equations se solve karna. Teesra, river-swimmer frame mein velocity calculate karna.`
            : `Is topic ke teen clear goals hain. Pehla, ${topic} ka core NCERT concept samajhna. Doosra aur main goal hai ${String(subject || '').toLowerCase() === 'biology' ? 'saare NCERT mechanisms aur diagrams ache se yaad rakhna' : 'NEET questions mein formula aur signs accurately apply karna'}. Teesra, common exam traps se bachna.`,
          check_in: { enabled: false },
        },
        {
          slide_number: 3,
          layout: isRelative1d ? 'formula_derivation' : String(subject || '').toLowerCase() === 'biology' ? 'concept_diagram' : 'formula_derivation',
          breadcrumb: (chapter || subject || 'NEET').toUpperCase(),
          title: isRelative1d ? 'Relative Velocity Formula & Sign Convention' : `Core Concept: ${topic}`,
          points: isRelative1d
            ? [
                { text: 'Choose one positive direction (usually rightwards as +x) before writing velocities.' },
                { text: 'For bodies moving in opposite directions, relative speed adds up: |v_AB| = v_A + v_B.' },
                { text: 'For bodies moving in the same direction, relative speed subtracts: |v_AB| = |v_A - v_B|.' },
              ]
            : [
                { text: excerpt || `${topic} builds directly on NCERT fundamentals and links cause to effect cleanly.` },
                {
                  text: String(subject || '').toLowerCase() === 'biology'
                    ? 'Focus on NCERT keywords, exact sequences, and structural features.'
                    : 'Always check units, signs, and boundary conditions before substituting values.',
                },
              ],
          equation: isRelative1d ? 'v_AB = v_A − v_B   and   a_AB = a_A − a_B' : '',
          annotations: [
            { at_progress: 0.35, type: 'underline', target: 'point_0', color: 'blue' },
            { at_progress: 0.65, type: 'underline', target: isRelative1d ? 'equation' : 'point_1', color: 'orange' },
          ],
          narration: isRelative1d
            ? `Sabse pehle ek positive direction fix kar lo. Agar do trains opposite direction mein aa rahi hain toh speeds add ho jati hain, aur same direction mein subtract hoti hain. Kya yeh concept clearly samajh aaya?`
            : `Ab core concept par dhyan do: ${excerpt || `${topic} ko samajhne ke liye NCERT definition aur sequence clear hona zaroori hai.`} ${String(subject || '').toLowerCase() === 'biology' ? 'Har NCERT keyword aur anatomical step carefully yaad rakho.' : 'Solve karte waqt units aur signs zaroor check karo.'} Kya aapko yeh topic samajh aaya?`,
          check_in: { enabled: true, prompt: 'Did you understand this topic clearly?' },
        },
      ],
    },
    { topic, subject, chapter, mode, studentName }
  );
}

function _inferNeetSubject(topic = '', explicitSubject = '') {
  if (explicitSubject && explicitSubject.trim()) return explicitSubject.trim();
  const t = String(topic || '').toLowerCase();
  if (/(gel electrophoresis|dna|rna|pcr|plasmid|pbr322|biotech|cloning|restriction|recombinant|cell|mitosis|meiosis|photosynthesis|respiration|nephron|kidney|glomerul|heart|cardiac|blood|hemoglobin|sarcomere|muscle|osteoclast|osteoblast|bone|pth|parathyroid|calcitonin|thyroid|insulin|glucagon|adrenal|pituitary|endocrine|calcium balance|synapse|neuron|genetics|mendel|allele|linkage|transcription|translation|operon|taxonomy|living world|plant|xylem|phloem|stomata|transpiration|animal|ecology|enzyme|hormone|reproduction|embryo|placenta|antibody|immunity|evolution)/.test(t)) {
    return 'Biology';
  }
  if (/(molarity|mole|orbital|quantum|hybridization|vsepr|enthalpy|equilibrium|electrochem|nernst|kinetics|iupac|isomer|alkane|alkene|phenol|aldehyde|ketone|amine|haloalkane|coordination|periodic|acid|base|ph|buffer|redox|titration|reagent)/.test(t)) {
    return 'Chemistry';
  }
  if (/(velocity|acceleration|motion|projectile|newton|friction|pulley|work|energy|rotational|torque|gravitation|thermodynamics|shm|wave|electrostatic|capacitor|current|kirchhoff|magnetic|faraday|optics|lens|prism|photoelectric|semiconductor|logic gate)/.test(t)) {
    return 'Physics';
  }
  return '';
}

const _wikiDiagramCache = new Map();
const _WIKI_UA = 'IndraprasthaNEETAcademy/1.0 (https://indraprasthaneetacademy.com)';

const _TYPE_TO_WIKI_ARTICLE = {
  nephron: 'Nephron',
  human_heart: 'Heart',
  heart: 'Heart',
  cardiac_cycle: 'Cardiac cycle',
  neuron: 'Neuron',
  synapse: 'Chemical synapse',
  chloroplast: 'Chloroplast',
  chloroplast_structure: 'Chloroplast',
  mitochondria: 'Mitochondrion',
  mitochondrion: 'Mitochondrion',
  dna_replication: 'DNA replication',
  replication_fork: 'DNA replication',
  antibody: 'Antibody',
  igg: 'Antibody',
  gel_electrophoresis: 'Agarose gel electrophoresis',
  pcr: 'Polymerase chain reaction',
  plasmid_pbr322: 'pBR322',
  galvanic_cell: 'Galvanic cell',
  daniell_cell: 'Daniell cell',
  convex_lens: 'Lens',
  concave_lens: 'Lens',
  concave_mirror: 'Curved mirror',
  projectile: 'Projectile motion',
  wheatstone_bridge: 'Wheatstone bridge',
  energy_profile: 'Activation energy',
  benzene: 'Benzene',
};

async function _fetchOnlineTextbookDiagram(rawQuery, fallbackType = '') {
  const cleanQuery = String(_TYPE_TO_WIKI_ARTICLE[fallbackType] || rawQuery || '').trim();
  if (!cleanQuery) return null;

  const cacheKey = cleanQuery.toLowerCase();
  if (_wikiDiagramCache.has(cacheKey)) {
    return _wikiDiagramCache.get(cacheKey);
  }

  try {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 3200);

    let articleTitle = _TYPE_TO_WIKI_ARTICLE[fallbackType] || '';
    if (!articleTitle) {
      const sUrl = `https://en.wikipedia.org/w/api.php?action=query&list=search&srsearch=${encodeURIComponent(cleanQuery)}&srlimit=2&format=json`;
      const sr = await fetch(sUrl, { signal: controller.signal, headers: { 'User-Agent': _WIKI_UA } });
      if (sr.ok) {
        const sd = await sr.json();
        articleTitle = String(sd?.query?.search?.[0]?.title || '').trim();
      }
    }

    if (!articleTitle) {
      clearTimeout(timer);
      return null;
    }

    const mUrl = `https://en.wikipedia.org/api/rest_v1/page/media-list/${encodeURIComponent(articleTitle.replace(/ /g, '_'))}`;
    const mr = await fetch(mUrl, { signal: controller.signal, headers: { 'User-Agent': _WIKI_UA } });
    clearTimeout(timer);
    if (!mr.ok) return null;

    const md = await mr.json();
    const qTokens = cleanQuery.toLowerCase().split(/\s+/).filter((w) => w.length >= 3);
    const items = (md.items || []).filter(
      (it) =>
        it.type === 'image' &&
        Array.isArray(it.srcset) &&
        it.srcset.length > 0 &&
        !/(-de\.|-fr\.|-es\.|-zh|_zh|-ru\.|-ja\.|lang=|Gnome|Icon|Question_book|Ambox|Commons-logo|Wiki|Red_pencil|\.gif$|diseccion|portrait|face|scientist|university|building)/i.test(
          it.title || ''
        )
    );

    const scored = items
      .map((it) => {
        const t = `${it.title || ''} ${it.caption?.text || ''}`.toLowerCase();
        let sc = 0;
        if (/\.svg$/i.test(it.title || '')) sc += 5;
        if (/(diagram|structure|scheme|cell|cycle|replication|pathway|anatomy|circuit|lens|mirror|bridge|profile|vector|plasmid|nephron|heart|neuron|chloroplast|mitochondr|galvanic|daniell|gel|pcr)/i.test(t)) {
          sc += 4;
        }
        if (/_en\.svg|-en\.svg/i.test(it.title || '')) sc += 4;
        for (const tok of qTokens) {
          if (t.includes(tok)) sc += 2;
        }
        if (/(photo|microscop|em_|tem_|mri|xray|scan)/i.test(t)) sc -= 3;
        const bestSrc = String(it.srcset[it.srcset.length - 1]?.src || '').trim();
        const url = bestSrc.startsWith('//') ? `https:${bestSrc}` : bestSrc;
        return { url, sc };
      })
      .filter((x) => x.url && x.sc >= 6)
      .sort((a, b) => b.sc - a.sc);

    const winner = scored[0]?.url || null;
    if (_wikiDiagramCache.size > 150) {
      const firstKey = _wikiDiagramCache.keys().next().value;
      _wikiDiagramCache.delete(firstKey);
    }
    _wikiDiagramCache.set(cacheKey, winner);
    return winner;
  } catch (err) {
    console.warn('[NAAI_WIKI_DIAG_WARN]', cleanQuery, err.message);
    return null;
  }
}

async function _enrichDeckWithRealTextbookImages(deck, topic) {
  if (!deck || !Array.isArray(deck.slides)) return deck;
  const visualTypes = new Set([
    ...Object.keys(_TYPE_TO_WIKI_ARTICLE),
    'image_url',
    'textbook_image',
    'biology_svg',
  ]);
  const perKeyUrl = new Map();

  for (const slide of deck.slides) {
    const d = slide?.diagram;
    if (!d || typeof d !== 'object') continue;
    const dType = String(d.type || '').toLowerCase().trim();
    const dId = String(d.diagram_id || '').toLowerCase().trim();
    const lookupKey = _TYPE_TO_WIKI_ARTICLE[dType]
      ? dType
      : _TYPE_TO_WIKI_ARTICLE[dId]
      ? dId
      : dType === 'image_url' || dType === 'textbook_image' || dType === 'scene'
      ? String(d.image_query || d.title || topic || '').trim()
      : '';

    if (!lookupKey || (!visualTypes.has(dType) && !visualTypes.has(dId) && dType !== 'scene')) {
      continue;
    }
    let url;
    if (perKeyUrl.has(lookupKey)) {
      url = perKeyUrl.get(lookupKey);
    } else {
      url = await _fetchOnlineTextbookDiagram(
        d.image_query || d.title || topic,
        _TYPE_TO_WIKI_ARTICLE[dType] ? dType : _TYPE_TO_WIKI_ARTICLE[dId] ? dId : ''
      );
      perKeyUrl.set(lookupKey, url);
    }
    if (url) {
      slide.diagram = {
        ...d,
        fallback_type: dType !== 'image_url' && dType !== 'textbook_image' ? dType : '',
        type: 'image_url',
        image_url: url,
      };
    } else if (dType === 'image_url' || dType === 'textbook_image') {
      slide.diagram = null;
    }
  }
  return deck;
}

async function generateInteractiveSlideDeck(pool, {
  topic,
  subject = '',
  chapter = '',
  mode = 'session',
  studentName = 'Student',
  localHour = null,
  language = 'english',
  question = '',
  visionHint = '',
}) {
  await ensureSessionTables(pool);
  const effectiveQuery = question || topic;
  const inferredSubject = _inferNeetSubject(effectiveQuery, subject);
  const hasExplicitMcqDetails =
    mode === 'doubt' &&
    (/\(\s*[A-Da-d1-4]\s*\)/.test(effectiveQuery) ||
      /Compounds\s*:|Structures\s*:|Options\s*:/i.test(effectiveQuery) ||
      /(cyclohexane|benzoic|oxane|pyran|phenol|nitrophenol|isomer|nitroethene|cresol|picric)/i.test(effectiveQuery));

  let rawChunks = hasExplicitMcqDetails
    ? []
    : await hybridRetrieve(pool, {
        question: effectiveQuery,
        includeUnpublished: false,
        limit: 5,
      });

  // Strictly filter out unrelated / low-score chunks from other subjects or chapters
  const chunks = rawChunks.filter((c) => {
    const scoreOk = (c.combined_score || 0) >= 0.55;
    if (!scoreOk) return false;
    if (inferredSubject && c.subject_name) {
      return c.subject_name.toLowerCase() === inferredSubject.toLowerCase();
    }
    return true;
  });

  const contextText = chunks
    .slice(0, 4)
    .map((c, i) => `[Academy Note ${i + 1}: ${String(c.source_title || '').replace(/\ballen\b/gi, 'Academy')}]\n${(c.text_content || '').slice(0, 600)}`)
    .join('\n\n');

  const firstName = String(studentName || 'Student').trim().split(/\s+/)[0] || 'Student';
  const { greeting, wish } = _buildTimeGreetingAndWish(firstName, localHour);
  const slideCountGuide = mode === 'doubt' ? '4 to 5 crisp slides' : '5 to 6 progressive slides';

  const userPrompt = [
    `Teaching Mode: ${mode === 'doubt' ? 'Direct Detailed Doubt Solving (Step-by-Step + Option Elimination)' : 'Interactive Lesson Session'}`,
    `Voice Language: Natural Indian Hinglish ONLY (Roman script Hindi + English NCERT scientific terms — NO Devanagari script, NO formal English-only narration)`,
    inferredSubject ? `Subject: ${inferredSubject}` : '',
    chapter ? `Chapter: ${chapter}` : '',
    `Topic / Question:\n${effectiveQuery}`,
    visionHint ? `Authoritative Visual Verification (directly observed from uploaded image — DO NOT contradict these structures or answer):\n${visionHint}` : '',
    contextText ? `Grounded Academy / NCERT Context:\n${contextText}` : '',
    mode === 'doubt'
      ? 'DOUBT SOLVING REQUIREMENT: Solve this EXACT question in COMPLETE detail! STRICT FIDELITY RULE: Use ONLY the exact compounds, IUPAC names, structures, options, and numbers provided in "Topic / Question" above. NEVER substitute a different remembered PYQ from memory (for instance, NEVER swap Cyclohexanecarboxylic acid, Benzoic acid, or Oxane-3/4-carboxylic acid with Acetic acid / CH3COOH / CCl3COOH / Propionic acid even if an exam year like NEET-II 2016 appears!). Break down Given data, exact Formula/Rule, full intermediate substitution/mechanism/proof without skipping steps, AND explain option-by-option why the correct option works and why each wrong option is incorrect!'
      : 'Ensure the MCQ slide proves HOW the answer is derived step-by-step and why distractors fail.',
    inferredSubject.toLowerCase() === 'biology'
      ? 'STRICT BIOLOGY RULE: Zero numerical calculation problems, zero arithmetic word problems, zero math equations. Use pure NCERT conceptual teaching and conceptual NEET MCQs ONLY. Show a diagram ONLY where a genuine NCERT textbook diagram fits (use nephron, human_heart, neuron, chloroplast, mitochondria, dna_replication, antibody, plasmid_pbr322, pcr, gel_electrophoresis, or null — NO clunky geometric scene boxes).'
      : 'Include a diagram ONLY on slides where a visual genuinely helps understand the concept/solving (otherwise keep diagram: null).',
    `Generate ${slideCountGuide} in natural Hinglish. DO NOT greet or welcome on Slide 1 — start Slide 1 DIRECTLY solving or explaining the topic/question!`,
  ]
    .filter(Boolean)
    .join('\n\n');

  try {
    const raw = await _callLlmJson({
      systemPrompt: SLIDE_DECK_SYSTEM_PROMPT,
      userPrompt,
      maxTokens: 3200,
    });
    if (raw && Array.isArray(raw.slides) && raw.slides.length >= 2) {
      const deck = _normalizeSlideDeck(raw, {
        topic: topic || effectiveQuery.slice(0, 80),
        subject: inferredSubject || chunks[0]?.subject_name || 'NEET',
        chapter: chapter || chunks[0]?.chapter_name || '',
        mode,
        studentName: firstName,
      });
      await _enrichDeckWithRealTextbookImages(deck, topic || effectiveQuery.slice(0, 80));
      return { deck, grounded_chunks: chunks.length };
    }
  } catch (err) {
    console.warn('[NAAI_SLIDE_DECK_GEN_WARN]', err.message);
  }

  const fallbackDeck = _buildDeterministicFallbackDeck({
    topic: topic || effectiveQuery.slice(0, 80),
    subject: inferredSubject || chunks[0]?.subject_name || 'NEET',
    chapter: chapter || chunks[0]?.chapter_name || '',
    mode,
    studentName: firstName,
    localHour,
    chunks,
  });
  await _enrichDeckWithRealTextbookImages(fallbackDeck, topic || effectiveQuery.slice(0, 80));
  return {
    deck: fallbackDeck,
    grounded_chunks: chunks.length,
  };
}

async function clarifySlideConcept({ slideTitle, slidePoints = [], userDoubt = '', studentName = 'Student' }) {
  const firstName = String(studentName || 'Student').trim().split(/\s+/)[0] || 'Student';
  const prompt = [
    `Current Slide Title: ${slideTitle}`,
    `Current Slide Content:\n${(slidePoints || []).join('\n')}`,
    userDoubt ? `Student's specific doubt: ${userDoubt}` : 'The student tapped Thumbs Down. Re-explain this concept much more simply in clear Indian Hinglish with a real-life example!',
    `Return strict JSON for ONE simplified clarification slide:
{
  "title": "Simple Explanation!",
  "points": [{"text": "Simple point 1"}, {"text": "Simple formula / trick point 2"}],
  "equation": "Optional clean formula",
  "annotations": [
    {"at_progress": 0.3, "type": "underline", "target": "point_0", "color": "blue"},
    {"at_progress": 0.65, "type": "note", "target": "point_1_below", "color": "green", "text": "Easy trick!"}
  ],
  "narration": "Koi baat nahi, isse ekdum simple example se samajhte hain... (natural Indian Hinglish, NO Devanagari, NO greeting)"
}`,
  ].join('\n\n');

  try {
    const raw = await _callLlmJson({
      systemPrompt: 'You are NA, a clear Indian NEET tutor. Re-explain the concept directly in natural Indian Hinglish (Roman Hindi + English NCERT terms, NO Devanagari) with a simple analogy. NO LaTeX.',
      userPrompt: prompt,
      maxTokens: 900,
    });
    if (raw && raw.narration) {
      return {
        title: String(raw.title || 'Simple Explanation!'),
        points: Array.isArray(raw.points)
          ? raw.points.map((p) => ({ text: String(p?.text || p || '').trim(), tag: '' })).filter((p) => p.text)
          : [],
        equation: String(raw.equation || '').trim(),
        annotations: Array.isArray(raw.annotations) ? raw.annotations : [],
        narration: normalizeScientificSpeech(String(raw.narration).trim()),
      };
    }
  } catch (err) {
    console.warn('[NAAI_CLARIFY_WARN]', err.message);
  }

  return {
    title: 'Simple Explanation!',
    points: [
      { text: 'Break the problem into two simple parts: Given values and What is asked.', tag: '' },
      { text: 'Identify the sign or NCERT concept first, then apply step by step.', tag: '' },
    ],
    equation: '',
    annotations: [
      { at_progress: 0.3, type: 'underline', target: 'point_0', color: 'blue', text: '' },
    ],
    narration: `Koi baat nahi, isse ekdum basic se samajhte hain. Sabse pehle dekho question mein kya diya hai aur kya pucha gaya hai, phir step by step solve karo.`,
  };
}

function _splitTextForFreeTts(text, maxLen = 175) {
  const sentences = text.split(/(?<=[.!?])\s+/);
  const chunks = [];
  let cur = '';
  for (const s of sentences) {
    if ((cur + ' ' + s).trim().length <= maxLen) {
      cur = (cur + ' ' + s).trim();
    } else {
      if (cur) chunks.push(cur);
      if (s.length <= maxLen) {
        cur = s;
      } else {
        const words = s.split(/\s+/);
        cur = '';
        for (const w of words) {
          if ((cur + ' ' + w).trim().length <= maxLen) cur = (cur + ' ' + w).trim();
          else {
            if (cur) chunks.push(cur);
            cur = w;
          }
        }
      }
    }
  }
  if (cur) chunks.push(cur);
  return chunks.slice(0, 12);
}

async function _fetchFreeIndianTtsMp3(text) {
  const parts = _splitTextForFreeTts(text, 175);
  const bufs = [];
  for (const part of parts) {
    const url = `https://translate.google.com/translate_tts?ie=UTF-8&tl=en-IN&client=tw-ob&q=${encodeURIComponent(part)}`;
    const r = await fetch(url, {
      headers: { 'User-Agent': 'Mozilla/5.0' },
    });
    if (!r.ok) throw new Error(`Free TTS HTTP ${r.status}`);
    bufs.push(Buffer.from(await r.arrayBuffer()));
  }
  return Buffer.concat(bufs);
}

let _cachedWorkingGeminiTtsModel = null;
let _cachedDiscoveredTtsModels = [];
let _cachedTtsModelsExpiry = 0;
let _geminiTtsQueue = Promise.resolve();

function _pcmToWavBuffer(pcmBuffer, sampleRate = 24000, channels = 1, bitsPerSample = 16) {
  const byteRate = (sampleRate * channels * bitsPerSample) / 8;
  const blockAlign = (channels * bitsPerSample) / 8;
  const header = Buffer.alloc(44);
  header.write('RIFF', 0);
  header.writeUInt32LE(36 + pcmBuffer.length, 4);
  header.write('WAVE', 8);
  header.write('fmt ', 12);
  header.writeUInt32LE(16, 16); // PCM fmt chunk size
  header.writeUInt16LE(1, 20); // PCM format = 1
  header.writeUInt16LE(channels, 22);
  header.writeUInt32LE(sampleRate, 24);
  header.writeUInt32LE(byteRate, 28);
  header.writeUInt16LE(blockAlign, 32);
  header.writeUInt16LE(bitsPerSample, 34);
  header.write('data', 36);
  header.writeUInt32LE(pcmBuffer.length, 40);
  return Buffer.concat([header, pcmBuffer]);
}

async function _runGeminiTtsCall({ geminiKey, modelName, scriptText, useSystemInstr = true, retryOnRateLimit = true }) {
  const body = {
    contents: [{ parts: [{ text: scriptText }] }],
    generationConfig: {
      responseModalities: ['AUDIO'],
      speechConfig: {
        voiceConfig: {
          prebuiltVoiceConfig: { voiceName: process.env.GEMINI_TTS_VOICE || 'Kore' },
        },
      },
    },
  };
  if (useSystemInstr) {
    body.systemInstruction = {
      parts: [
        {
          text: 'Speak naturally in a warm, clear Indian Hindi-English (Hinglish) tutor accent at a steady 1x pace. Read ONLY the exact text provided without adding any extra words.',
        },
      ],
    };
  }

  const resp = await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(modelName)}:generateContent?key=${encodeURIComponent(geminiKey)}`,
    {
      method: 'POST',
      signal: AbortSignal.timeout(18000),
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    }
  );

  if (!resp.ok) {
    const et = await resp.text().catch(() => '');
    if (resp.status === 400 && useSystemInstr && /systemInstruction|instruction|not supported|not enabled/i.test(et)) {
      return await _runGeminiTtsCall({ geminiKey, modelName, scriptText, useSystemInstr: false, retryOnRateLimit });
    }
    if ((resp.status === 429 || resp.status === 503) && retryOnRateLimit) {
      await new Promise((r) => setTimeout(r, 2500));
      return await _runGeminiTtsCall({ geminiKey, modelName, scriptText, useSystemInstr, retryOnRateLimit: false });
    }
    console.warn('[NAAI_GEMINI_TTS_WARN]', modelName, resp.status, et.slice(0, 160));
    return { buf: null, fatal: resp.status === 400 || resp.status === 403 };
  }

  const data = await resp.json();
  const parts = Array.isArray(data.candidates?.[0]?.content?.parts) ? data.candidates[0].content.parts : [];
  for (const p of parts) {
    const inline = p?.inlineData || p?.inline_data;
    if (inline?.data) {
      const rawBuf = Buffer.from(inline.data, 'base64');
      const mime = String(inline.mimeType || inline.mime_type || '').toLowerCase();
      _cachedWorkingGeminiTtsModel = modelName;
      if (rawBuf.slice(0, 4).toString('ascii') === 'RIFF' || mime.includes('mpeg') || mime.includes('mp3')) {
        return { buf: rawBuf, fatal: false };
      }
      const rateMatch = mime.match(/rate=(\d+)/);
      const rate = rateMatch ? parseInt(rateMatch[1], 10) : 24000;
      return { buf: _pcmToWavBuffer(rawBuf, rate || 24000, 1, 16), fatal: false };
    }
  }
  return { buf: null, fatal: false };
}

function _synthesizeGeminiTtsWav(cleanText) {
  const geminiKey = (process.env.GEMINI_API_KEY || process.env.GOOGLE_AI_API_KEY || '').trim();
  if (!geminiKey) return Promise.resolve(null);

  const task = async () => {
    // Auto-discover any active TTS models once and cache for 30 min
    if (!_cachedDiscoveredTtsModels.length || Date.now() > _cachedTtsModelsExpiry) {
      try {
        const lr = await fetch(
          `https://generativelanguage.googleapis.com/v1beta/models?key=${encodeURIComponent(geminiKey)}`,
          { signal: AbortSignal.timeout(4000) }
        );
        if (lr.ok) {
          const ld = await lr.json();
          const found = (ld.models || [])
            .filter((m) => Array.isArray(m.supportedGenerationMethods) && m.supportedGenerationMethods.includes('generateContent'))
            .map((m) => String(m.name || '').replace(/^models\//, ''))
            .filter((id) => /tts/i.test(id));
          if (found.length > 0) {
            _cachedDiscoveredTtsModels = found;
            _cachedTtsModelsExpiry = Date.now() + 30 * 60 * 1000;
          }
        }
      } catch (_) {}
    }

    const presets = [
      ...(process.env.GEMINI_TTS_MODEL ? [process.env.GEMINI_TTS_MODEL.trim()] : []),
      ...(_cachedWorkingGeminiTtsModel ? [_cachedWorkingGeminiTtsModel] : []),
      'gemini-3.8-flash-tts',
      'gemini-3.8-flash-lite-tts',
      'gemini-2.5-flash-preview-tts',
    ];
    const ttsModels = [...new Set([...presets, ..._cachedDiscoveredTtsModels])].slice(0, 4);
    const scriptText = String(cleanText || '').slice(0, 1400).trim();

    for (const modelName of ttsModels) {
      try {
        const { buf, fatal } = await _runGeminiTtsCall({ geminiKey, modelName, scriptText });
        if (buf) {
          await new Promise((r) => setTimeout(r, 550));
          return buf;
        }
        // If our locked working model hit a rate-limit burst, wait once more and retry it so all slides keep the same voice
        if (!fatal && _cachedWorkingGeminiTtsModel === modelName) {
          await new Promise((r) => setTimeout(r, 2500));
          const retry = await _runGeminiTtsCall({ geminiKey, modelName, scriptText, retryOnRateLimit: false });
          if (retry.buf) {
            await new Promise((r) => setTimeout(r, 550));
            return retry.buf;
          }
        }
        if (fatal) break;
      } catch (err) {
        if (_cachedWorkingGeminiTtsModel === modelName) _cachedWorkingGeminiTtsModel = null;
        console.warn('[NAAI_GEMINI_TTS_ERR]', modelName, err.message);
      }
    }
    return null;
  };

  const queued = _geminiTtsQueue.then(task, task);
  _geminiTtsQueue = queued.catch(() => null);
  return queued;
}

async function synthesizeSpeechMp3({ text, voice = 'coral' }) {
  const cleanText = normalizeScientificSpeech(String(text || ''));
  if (!cleanText) throw new Error('Text is required for TTS');

  const safeVoice = ['alloy', 'ash', 'ballad', 'coral', 'echo', 'fable', 'nova', 'onyx', 'sage', 'shimmer'].includes(voice)
    ? voice
    : 'coral';
  const cacheKey = crypto.createHash('sha1').update(`${safeVoice}|${cleanText}`).digest('hex');

  if (_ttsCache.has(cacheKey)) {
    const cached = _ttsCache.get(cacheKey);
    _ttsCache.delete(cacheKey);
    _ttsCache.set(cacheKey, cached);
    return cached;
  }

  let audioBuffer = null;
  const openAiKey = (process.env.OPENAI_API_KEY || process.env.CHATGPT_API_KEY || '').trim();
  if (openAiKey && Date.now() > _openAiCooldownUntil) {
    const OpenAI = require('openai');
    const client = new OpenAI({ apiKey: openAiKey, timeout: 12000 });
    try {
      const resp = await client.audio.speech.create({
        model: 'gpt-4o-mini-tts',
        voice: safeVoice,
        speed: 1.0,
        input: cleanText.slice(0, 2000),
        instructions:
          'Speak in a warm, clear Indian Hinglish teacher voice (natural conversational Hindi-English mix), steady 1x pacing for a NEET student.',
        response_format: 'mp3',
      });
      audioBuffer = Buffer.from(await resp.arrayBuffer());
    } catch (err) {
      if (err?.status === 429 || String(err?.message || '').includes('429')) {
        _openAiCooldownUntil = Date.now() + 15 * 60 * 1000;
      }
      console.warn('[NAAI_TTS_PRIMARY_WARN]', err.message);
      if (Date.now() > _openAiCooldownUntil) {
        try {
          const fallbackVoice = ['alloy', 'echo', 'fable', 'onyx', 'nova', 'shimmer'].includes(safeVoice)
            ? safeVoice
            : 'nova';
          const resp2 = await client.audio.speech.create({
            model: 'tts-1',
            voice: fallbackVoice,
            speed: 1.0,
            input: cleanText.slice(0, 2000),
            response_format: 'mp3',
          });
          audioBuffer = Buffer.from(await resp2.arrayBuffer());
        } catch (err2) {
          console.warn('[NAAI_TTS_OPENAI_FALLBACK_WARN]', err2.message);
        }
      }
    }
  }

  if (!audioBuffer) {
    audioBuffer = await _synthesizeGeminiTtsWav(cleanText);
  }

  if (!audioBuffer) {
    return null;
  }

  if (_ttsCache.size >= MAX_TTS_CACHE) {
    const oldestKey = _ttsCache.keys().next().value;
    _ttsCache.delete(oldestKey);
  }
  _ttsCache.set(cacheKey, audioBuffer);
  return audioBuffer;
}

module.exports = {
  ensureSessionTables,
  getCourseCatalog,
  searchSessions,
  generateInteractiveSlideDeck,
  clarifySlideConcept,
  synthesizeSpeechMp3,
};

