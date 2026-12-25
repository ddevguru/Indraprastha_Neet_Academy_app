const crypto = require('crypto');
const { hybridRetrieve } = require('./naAiService');
const { normalizeScientificSpeech } = require('./scientificSpeechNormalizer');

const GROQ_API_KEY = (process.env.GROQ_API_KEY || '').trim();
const GROQ_MODEL = (process.env.GROQ_MODEL || 'openai/gpt-oss-120b').trim();
const GROQ_BASE_URL = (process.env.GROQ_BASE_URL || 'https://api.groq.com/openai/v1').trim();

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
1. "narration" MUST be strictly in warm, natural, conversational **Indian English ONLY** (NO Hindi, NO Hinglish words like "chalo", "aaj", "samajh", "kya", "dekho", "sahi"). Speak like an approachable, sharp Indian NEET faculty member — e.g., "Hi <Name>, welcome to my class! Let us begin today's lesson.", "Observe carefully...", "Did you understand this clearly?".
2. Keep slide text, titles, bullets, and equations crisp and clean in **Indian English** with **Scientific Unicode ONLY** (NO LaTeX '$', NO '\\frac', NO '\\text'; use ₀₁₂₃, ⁰¹²³, →, ×, Δ, √, λ, π, α, β, °).
3. In "narration", ALWAYS write crisp, natural speakable Indian English:
   - Chemical elements & compounds: ALWAYS write full names (write "potassium" instead of "K", "sodium" instead of "Na", "calcium" instead of "Ca", "potassium hydroxide" instead of "KOH", "sulfuric acid" instead of "H2SO4").
   - Equilibrium & rate constants: write spaced capital letters ("K A" instead of "Ka", "K B" instead of "Kb", "K P" instead of "Kp", "K S P" instead of "Ksp", "p K A" instead of "pKa", "p H" instead of "pH").
   - Powers, signs, Greek symbols & units: write full spoken forms ("10 to the power minus 3", "x squared", "meters per second squared", "kilojoules per mole", "delta x", "Option B", "equals", "gives").
   - Keep narration brisk, energetic, and concise (2-4 crisp sentences per slide) without markdown symbols or brackets.
4. Personalize Slide 1 narration with the student's first name if provided!

SLIDE ARCHITECTURE (generate 6-7 slides for an AI Session, or 4-5 slides for an AI Doubt):
Each slide MUST follow one of these layouts:
- "hero_hook" (Slide 1): Title + chapter breadcrumb + intriguing real-world/exam hook question + schematic diagram card + timed pen annotations!
- "learning_goals" (Slide 2): Title "LEARNING GOAL(S)", 3 crisp goal bullets, timed pen underlines/circles + "MAIN GOAL" pointer + handwritten formula notes beside points, check_in=false.
- "concept_diagram" (Slide 3-4): Clear conceptual breakdown + visual vector/process/reaction/biology diagram + timed pen annotations, check_in=false.
- "formula_derivation" (Slide 4-5): Core formula/mechanism/rules + step-by-step derivation + highlighted equation box + timed pen annotations, check_in=false.
- "worked_example" or "mcq_solve": Realistic NEET numerical or MCQ solved step by step, plus common NEET exam trap, check_in=false.
- "summary_check" (Last Slide ONLY): 3 ultra-crisp NEET takeaways + 1 quick self-check question, check_in=true ("Did you understand this topic clearly?"). Ask the check-in question ONLY on the very last slide, never on earlier slides.

DIAGRAM TYPES YOU CAN SPECIFY IN "diagram":
- "motion_1d": {"type":"motion_1d","title":"How fast does it rush past?","caption":"What do you notice?","bodies":[{"label":"train B","velocity":"v_B","dir":"left"},{"label":"train A","velocity":"v_A","dir":"right","observer":true}],"highlight_eq":"v_BA = ?"}
- "vector": {"type":"vector","title":"Vector / Force Diagram","caption":"...","vectors":[{"label":"F₁","angle_deg":0,"color":"orange"},{"label":"F₂","angle_deg":60,"color":"blue"}],"resultant":"R = √(F₁² + F₂² + 2F₁F₂cosθ)"}
- "graph": {"type":"graph","title":"...","x_label":"t (s)","y_label":"v (m/s)","curve":"linear_up | linear_down | parabola | hyperbola | sigmoid","caption":"Slope = dv/dt = a"}
- "flowchart": {"type":"flowchart","title":"...","steps":[{"label":"Step 1","sub":"..."},{"label":"Step 2","sub":"..."},{"label":"Step 3","sub":"..."}],"caption":"..."}
- "reaction": {"type":"reaction","title":"...","reactants":"...","condition":"...","products":"...","caption":"..."}
- "comparison": {"type":"comparison","title":"...","left_title":"...","left_items":["..."],"right_title":"...","right_items":["..."],"caption":"..."}

LIVE TEACHER PEN ANNOTATIONS ("annotations" array on each slide):
Each annotation animates live with a moving pen tip as the teacher speaks!
Allowed items:
- {"at_progress": 0.25, "type": "checkmark", "target": "diagram", "color": "red"}
- {"at_progress": 0.40, "type": "circle", "target": "diagram_center", "color": "blue"}
- {"at_progress": 0.55, "type": "underline", "target": "hook", "color": "red"}
- {"at_progress": 0.65, "type": "note", "target": "hook_below", "color": "green", "text": "seen speed > v_A, v_B"}
- {"at_progress": 0.28, "type": "underline", "target": "point_0", "color": "red"}
- {"at_progress": 0.35, "type": "note", "target": "point_0_right", "color": "blue", "text": "v_AB = v_A - v_B"}
- {"at_progress": 0.52, "type": "circle", "target": "point_1", "color": "red"}
- {"at_progress": 0.58, "type": "note", "target": "point_1_left", "color": "red", "text": "MAIN GOAL"}
- {"at_progress": 0.64, "type": "note", "target": "point_1_right", "color": "blue", "text": "use u_rel, a_rel, s_rel"}
- {"at_progress": 0.78, "type": "underline", "target": "point_2", "color": "red"}
- {"at_progress": 0.84, "type": "note", "target": "point_2_below", "color": "blue", "text": "with: v+u, against: v-u"}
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
      "narration": "Hi Deepak, welcome to my class! Let us begin today's lesson...",
      "check_in": {"enabled": false, "prompt": "Did you understand this clearly?"}
    }
  ]
}`;

async function _callLlmJson({ systemPrompt, userPrompt, maxTokens = 3600 }) {
  // 1. Prefer Groq if configured
  if (GROQ_API_KEY) {
    try {
      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), 32000);
      const resp = await fetch(`${GROQ_BASE_URL}/chat/completions`, {
        method: 'POST',
        signal: controller.signal,
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${GROQ_API_KEY}`,
        },
        body: JSON.stringify({
          model: GROQ_MODEL,
          temperature: 0.25,
          max_tokens: maxTokens,
          response_format: { type: 'json_object' },
          messages: [
            { role: 'system', content: systemPrompt },
            { role: 'user', content: userPrompt },
          ],
        }),
      });
      clearTimeout(timer);
      if (resp.ok) {
        const data = await resp.json();
        let raw = String(data.choices?.[0]?.message?.content || '').trim();
        raw = raw.replace(/^```(?:json)?\s*/i, '').replace(/\s*```$/i, '').trim();
        return JSON.parse(raw);
      }
    } catch (err) {
      console.warn('[NAAI_SLIDE_GROQ_WARN]', err.message);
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
    const points = Array.isArray(s.points)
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
      ? s.annotations.map((a) => ({
          at_progress: Math.max(0.05, Math.min(0.95, Number(a?.at_progress ?? 0.35))),
          type: String(a?.type || 'underline'),
          target: String(a?.target || 'point_0'),
          color: String(a?.color || 'red'),
          text: String(a?.text || '').trim(),
        }))
      : [];

    return {
      slide_number: num,
      total_slides: total,
      layout: String(s.layout || (idx === 0 ? 'hero_hook' : idx === 1 ? 'learning_goals' : 'concept_diagram')),
      breadcrumb: String(s.breadcrumb || chapter || subject || 'NEET').toUpperCase(),
      title: String(s.title || topic || 'Concept Lesson').trim(),
      hook_question: String(s.hook_question || '').trim(),
      points,
      equation: String(s.equation || '').trim(),
      diagram: s.diagram && typeof s.diagram === 'object' ? s.diagram : null,
      annotations,
      narration: normalizeScientificSpeech(
        String(s.narration || '').trim() || `Now ${firstName}, let us understand ${s.title || topic} step by step.`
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
            ? `${greeting} ${wish} Let us begin today's lesson on Relative Motion in 1D. Look at this picture: two trains are passing each other on parallel tracks. When you sit inside Train A and Train B passes by, it appears much faster than either train is actually moving. By the end of this lesson, you will be able to calculate that exact relative speed.`
            : `${greeting} ${wish} Let us begin today's lesson on ${topic}. By the end of this lesson, you will be able to solve NEET questions on this topic with complete confidence.`,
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
                { text: `Apply key formulas and rules to solve NEET-level questions.` },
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
            ? `In this topic, we have three clear learning goals. First, computing the relative velocity of one body with respect to another using v A B equals v A minus v B. Second, and this is our main goal, solving two-body problems using relative equations of motion. Third, finding a swimmer's velocity from the river bank when moving with or against a stream.`
            : `We have three learning goals in this topic. First, mastering the NCERT concept of ${topic}. Second, and this is our main goal, applying formulas accurately in NEET problems. Third, avoiding common exam traps.`,
          check_in: { enabled: false },
        },
        {
          slide_number: 3,
          layout: 'formula_derivation',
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
                { text: 'Always check units, signs, and boundary conditions before substituting values.' },
              ],
          equation: isRelative1d ? 'v_AB = v_A − v_B   and   a_AB = a_A − a_B' : '',
          annotations: [
            { at_progress: 0.35, type: 'underline', target: 'point_0', color: 'blue' },
            { at_progress: 0.65, type: 'underline', target: isRelative1d ? 'equation' : 'point_1', color: 'orange' },
          ],
          narration: isRelative1d
            ? `Let us now look at the core formula and sign convention. Always pick one direction as positive first. If two trains move in opposite directions, their speeds add up, which is why the passing train seems so fast! When moving in the same direction, the speeds subtract. Did you understand this topic clearly?`
            : `Now let us examine the core concept. ${excerpt || `In ${topic}, the key is to clearly understand the definition and boundary conditions.`} Always verify your units and signs before calculating. Did you understand this topic clearly?`,
          check_in: { enabled: true, prompt: 'Did you understand this topic clearly?' },
        },
      ],
    },
    { topic, subject, chapter, mode, studentName }
  );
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
}) {
  await ensureSessionTables(pool);
  const effectiveQuery = question || topic;
  const chunks = await hybridRetrieve(pool, {
    question: effectiveQuery,
    includeUnpublished: false,
    limit: 5,
  });

  const contextText = chunks
    .slice(0, 4)
    .map((c, i) => `[Academy Note ${i + 1}: ${String(c.source_title || '').replace(/\ballen\b/gi, 'Academy')}]\n${(c.text_content || '').slice(0, 600)}`)
    .join('\n\n');

  const firstName = String(studentName || 'Student').trim().split(/\s+/)[0] || 'Student';
  const { greeting, wish } = _buildTimeGreetingAndWish(firstName, localHour);
  const slideCountGuide = mode === 'doubt' ? '4 to 5 crisp slides' : '6 to 7 progressive slides';

  const userPrompt = [
    `Student First Name: ${firstName}`,
    `Teaching Mode: ${mode === 'doubt' ? 'Doubt Solving' : 'Interactive Lesson Session'}`,
    `Voice Language: Strictly Indian English ONLY (NO Hindi or Hinglish words)`,
    subject ? `Subject: ${subject}` : '',
    chapter ? `Chapter: ${chapter}` : '',
    `Topic / Question:\n${effectiveQuery}`,
    contextText ? `Grounded Academy / NCERT Context:\n${contextText}` : '',
    `Generate ${slideCountGuide} following the exact layout & timed pen annotation format. Start Slide 1 narration with: "${greeting} ${wish} Let us begin today's lesson..."`,
  ]
    .filter(Boolean)
    .join('\n\n');

  try {
    const raw = await _callLlmJson({
      systemPrompt: SLIDE_DECK_SYSTEM_PROMPT,
      userPrompt,
      maxTokens: 3800,
    });
    if (raw && Array.isArray(raw.slides) && raw.slides.length >= 2) {
      const deck = _normalizeSlideDeck(raw, {
        topic: topic || effectiveQuery.slice(0, 80),
        subject: subject || chunks[0]?.subject_name || 'NEET',
        chapter: chapter || chunks[0]?.chapter_name || '',
        mode,
        studentName: firstName,
      });
      return { deck, grounded_chunks: chunks.length };
    }
  } catch (err) {
    console.warn('[NAAI_SLIDE_DECK_GEN_WARN]', err.message);
  }

  return {
    deck: _buildDeterministicFallbackDeck({
      topic: topic || effectiveQuery.slice(0, 80),
      subject: subject || chunks[0]?.subject_name || 'NEET',
      chapter: chapter || chunks[0]?.chapter_name || '',
      mode,
      studentName: firstName,
      localHour,
      chunks,
    }),
    grounded_chunks: chunks.length,
  };
}

async function clarifySlideConcept({ slideTitle, slidePoints = [], userDoubt = '', studentName = 'Student' }) {
  const firstName = String(studentName || 'Student').trim().split(/\s+/)[0] || 'Student';
  const prompt = [
    `Student Name: ${firstName}`,
    `Current Slide Title: ${slideTitle}`,
    `Current Slide Content:\n${(slidePoints || []).join('\n')}`,
    userDoubt ? `Student's specific doubt: ${userDoubt}` : 'The student tapped Thumbs Down (did not understand clearly). Re-explain this concept much more simply in clear Indian English with an everyday analogy!',
    `Return strict JSON for ONE simplified clarification slide:
{
  "title": "Let's Make It Super Simple!",
  "points": [{"text": "Simple intuition point 1"}, {"text": "Simple formula / trick point 2"}],
  "equation": "Optional super clean formula",
  "annotations": [
    {"at_progress": 0.3, "type": "underline", "target": "point_0", "color": "blue"},
    {"at_progress": 0.65, "type": "note", "target": "point_1_right", "color": "green", "text": "Easy trick!"}
  ],
  "narration": "No problem ${firstName}, let us understand this with a very simple everyday example... (strictly Indian English, NO Hindi)"
}`,
  ].join('\n\n');

  try {
    const raw = await _callLlmJson({
      systemPrompt: 'You are NA, a warm, patient Indian NEET tutor. Re-explain the slide concept strictly in simple Indian English (NO Hindi/Hinglish) with everyday analogies. NO LaTeX.',
      userPrompt: prompt,
      maxTokens: 900,
    });
    if (raw && raw.narration) {
      return {
        title: String(raw.title || "Let's Simplify This!"),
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
    title: "Let's Simplify This!",
    points: [
      { text: 'Break the problem into two simple parts: What is given, and what is asked.', tag: '' },
      { text: 'Focus on the direction/sign first, then apply the basic relation.', tag: '' },
    ],
    equation: '',
    annotations: [
      { at_progress: 0.3, type: 'underline', target: 'point_0', color: 'blue', text: '' },
    ],
    narration: `No problem ${firstName}! Let us break this down from the basics. First identify what is given and what the question asks, then apply the formula step by step.`,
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
        speed: 1.12,
        input: cleanText.slice(0, 2000),
        instructions:
          'Speak in a warm, friendly, energetic Indian English teacher voice (pure Indian English only, no Hindi), brisk clear pacing for a NEET student.',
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
            speed: 1.12,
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

