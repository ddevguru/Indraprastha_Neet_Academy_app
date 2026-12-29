/**
 * Normalizes scientific text (chemical reactions, element symbols, equilibrium constants,
 * powers/exponents, math operators, Greek symbols, and physics/chemistry units) into
 * crisp, unambiguous spoken Indian English for TTS engines.
 */

const SUPERSCRIPT_MAP = {
  '⁰': '0',
  '¹': '1',
  '²': '2',
  '³': '3',
  '⁴': '4',
  '⁵': '5',
  '⁶': '6',
  '⁷': '7',
  '⁸': '8',
  '⁹': '9',
  '⁺': '+',
  '⁻': '-',
  'ⁿ': 'n',
  'ˣ': 'x',
};

const SUBSCRIPT_MAP = {
  '₀': '0',
  '₁': '1',
  '₂': '2',
  '₃': '3',
  '₄': '4',
  '₅': '5',
  '₆': '6',
  '₇': '7',
  '₈': '8',
  '₉': '9',
  'ₐ': 'a',
  'ₑ': 'e',
  'ₚ': 'p',
  'ₓ': 'x',
  'ₙ': 'n',
};

const CHEMICAL_COMPOUNDS = [
  [/KMnO[₄4](?![a-zA-Z0-9₀-₉])/g, 'potassium permanganate'],
  [/K[₂2]Cr[₂2]O[₇7](?![a-zA-Z0-9₀-₉])/g, 'potassium dichromate'],
  [/K[₂2]SO[₄4](?![a-zA-Z0-9₀-₉])/g, 'potassium sulfate'],
  [/K[₂2]CO[₃3](?![a-zA-Z0-9₀-₉])/g, 'potassium carbonate'],
  [/KHCO[₃3](?![a-zA-Z0-9₀-₉])/g, 'potassium bicarbonate'],
  [/KNO[₃3](?![a-zA-Z0-9₀-₉])/g, 'potassium nitrate'],
  [/KOH(?![a-zA-Z0-9₀-₉])/g, 'potassium hydroxide'],
  [/KCl(?![a-zA-Z0-9₀-₉])/g, 'potassium chloride'],
  [/KBr(?![a-zA-Z0-9₀-₉])/g, 'potassium bromide'],
  [/KI(?![a-zA-Z0-9₀-₉])/g, 'potassium iodide'],
  [/Na[₂2]CO[₃3](?![a-zA-Z0-9₀-₉])/g, 'sodium carbonate'],
  [/NaHCO[₃3](?![a-zA-Z0-9₀-₉])/g, 'sodium bicarbonate'],
  [/Na[₂2]SO[₄4](?![a-zA-Z0-9₀-₉])/g, 'sodium sulfate'],
  [/NaOH(?![a-zA-Z0-9₀-₉])/g, 'sodium hydroxide'],
  [/NaCl(?![a-zA-Z0-9₀-₉])/g, 'sodium chloride'],
  [/Ca\(OH\)[₂2](?![a-zA-Z0-9₀-₉])/g, 'calcium hydroxide'],
  [/CaCO[₃3](?![a-zA-Z0-9₀-₉])/g, 'calcium carbonate'],
  [/CaSO[₄4](?![a-zA-Z0-9₀-₉])/g, 'calcium sulfate'],
  [/CaO(?![a-zA-Z0-9₀-₉])/g, 'calcium oxide'],
  [/CaCl[₂2](?![a-zA-Z0-9₀-₉])/g, 'calcium chloride'],
  [/Mg\(OH\)[₂2](?![a-zA-Z0-9₀-₉])/g, 'magnesium hydroxide'],
  [/MgSO[₄4](?![a-zA-Z0-9₀-₉])/g, 'magnesium sulfate'],
  [/MgCl[₂2](?![a-zA-Z0-9₀-₉])/g, 'magnesium chloride'],
  [/MgO(?![a-zA-Z0-9₀-₉])/g, 'magnesium oxide'],
  [/Fe\(OH\)[₃3](?![a-zA-Z0-9₀-₉])/g, 'ferric hydroxide'],
  [/Fe\(OH\)[₂2](?![a-zA-Z0-9₀-₉])/g, 'ferrous hydroxide'],
  [/Fe[₂2]O[₃3](?![a-zA-Z0-9₀-₉])/g, 'ferric oxide'],
  [/Fe[₃3]O[₄4](?![a-zA-Z0-9₀-₉])/g, 'iron oxide'],
  [/FeSO[₄4](?![a-zA-Z0-9₀-₉])/g, 'ferrous sulfate'],
  [/FeCl[₃3](?![a-zA-Z0-9₀-₉])/g, 'ferric chloride'],
  [/Cu\(OH\)[₂2](?![a-zA-Z0-9₀-₉])/g, 'copper hydroxide'],
  [/CuSO[₄4](?![a-zA-Z0-9₀-₉])/g, 'copper sulfate'],
  [/CuO(?![a-zA-Z0-9₀-₉])/g, 'copper oxide'],
  [/ZnSO[₄4](?![a-zA-Z0-9₀-₉])/g, 'zinc sulfate'],
  [/Al\(OH\)[₃3](?![a-zA-Z0-9₀-₉])/g, 'aluminium hydroxide'],
  [/AgNO[₃3](?![a-zA-Z0-9₀-₉])/g, 'silver nitrate'],
  [/AgCl(?![a-zA-Z0-9₀-₉])/g, 'silver chloride'],
  [/H[₂2]SO[₄4](?![a-zA-Z0-9₀-₉])/g, 'sulfuric acid'],
  [/HNO[₃3](?![a-zA-Z0-9₀-₉])/g, 'nitric acid'],
  [/H[₃3]PO[₄4](?![a-zA-Z0-9₀-₉])/g, 'phosphoric acid'],
  [/CH[₃3]COOH(?![a-zA-Z0-9₀-₉])/g, 'acetic acid'],
  [/C[₂2]H[₅5]OH(?![a-zA-Z0-9₀-₉])/g, 'ethanol'],
  [/C[₆6]H[₁1][₂2]O[₆6](?![a-zA-Z0-9₀-₉])/g, 'glucose'],
  [/HCl(?![a-zA-Z0-9₀-₉])/g, 'H C L'],
  [/H[₂2]O[₂2](?![a-zA-Z0-9₀-₉])/g, 'hydrogen peroxide'],
  [/H[₂2]O(?![a-zA-Z0-9₀-₉])/g, 'H 2 O'],
  [/CO[₂2](?![a-zA-Z0-9₀-₉])/g, 'C O 2'],
  [/SO[₂2](?![a-zA-Z0-9₀-₉])/g, 'S O 2'],
  [/SO[₃3](?![a-zA-Z0-9₀-₉])/g, 'S O 3'],
  [/NO[₂2](?![a-zA-Z0-9₀-₉])/g, 'N O 2'],
  [/NH[₃3](?![a-zA-Z0-9₀-₉])/g, 'ammonia'],
  [/CH[₄4](?![a-zA-Z0-9₀-₉])/g, 'methane'],
  [/H[₂2](?![a-zA-Z0-9₀-₉])/g, 'H 2'],
  [/O[₂2](?![a-zA-Z0-9₀-₉])/g, 'O 2'],
  [/N[₂2](?![a-zA-Z0-9₀-₉])/g, 'N 2'],
  [/Cl[₂2](?![a-zA-Z0-9₀-₉])/g, 'C L 2'],
  [/Br[₂2](?![a-zA-Z0-9₀-₉])/g, 'B R 2'],
  [/I[₂2](?![a-zA-Z0-9₀-₉])/g, 'I 2'],
  [/F[₂2](?![a-zA-Z0-9₀-₉])/g, 'F 2'],
];

const ION_REPLACEMENTS = [
  [/Fe[³3][⁺+]/g, 'iron 3 plus ion'],
  [/Fe[²2][⁺+]/g, 'iron 2 plus ion'],
  [/Cu[²2][⁺+]/g, 'copper 2 plus ion'],
  [/Ca[²2][⁺+]/g, 'calcium 2 plus ion'],
  [/Mg[²2][⁺+]/g, 'magnesium 2 plus ion'],
  [/Zn[²2][⁺+]/g, 'zinc 2 plus ion'],
  [/Al[³3][⁺+]/g, 'aluminium 3 plus ion'],
  [/NH[₄4][⁺+]/g, 'ammonium ion'],
  [/SO[₄4][²2][⁻-]|SO4--/g, 'sulfate 2 minus ion'],
  [/CO[₃3][²2][⁻-]|CO3--/g, 'carbonate 2 minus ion'],
  [/NO[₃3][⁻-]/g, 'nitrate ion'],
  [/OH[⁻-]/g, 'hydroxide ion'],
  [/Cl[⁻-]/g, 'chloride ion'],
  [/Br[⁻-]/g, 'bromide ion'],
  [/K[⁺+]/g, 'potassium ion'],
  [/Na[⁺+]/g, 'sodium ion'],
  [/(?<![a-zA-Z])H[⁺+]/g, 'H plus ion'],
  [/(?<![a-zA-Z])e[⁻-]/g, 'electron'],
];

const EQUILIBRIUM_AND_VARS = [
  [/\bpK_?a(?![a-zA-Z0-9])|pKₐ/g, 'p K A'],
  [/\bpK_?b(?![a-zA-Z0-9])/g, 'p K B'],
  [/\bpK_?w(?![a-zA-Z0-9])/g, 'p K W'],
  [/\bpOH\b/g, 'p O H'],
  [/\bpH\b/g, 'p H'],
  [/\bK_?sp\b/g, 'K S P'],
  [/\bK_?a(?![a-zA-Z0-9])|Kₐ/g, 'K A'],
  [/\bK_?b\b/g, 'K B'],
  [/\bK_?p(?![a-zA-Z0-9])|Kₚ/g, 'K P'],
  [/\bK_?c\b/g, 'K C'],
  [/\bK_?w\b/g, 'K W'],
  [/\bv_AB\b/g, 'v A B'],
  [/\bv_BA\b/g, 'v B A'],
  [/\bv_rel\b/g, 'v relative'],
  [/\bu_rel\b/g, 'u relative'],
  [/\ba_rel\b/g, 'a relative'],
  [/\bs_rel\b/g, 's relative'],
  [/\bg_eff\b/g, 'g effective'],
  [/\b([a-zA-Z])_([A-Za-z0-9]+)\b/g, (_, base, sub) => `${base} ${sub.split('').join(' ')}`],
];

const UNIT_REPLACEMENTS = [
  [/m\s*\/\s*s[²2]|m\s*[·.]?\s*s[⁻-]²|m\s*[·.]?\s*s\^-?2/g, 'meters per second squared'],
  [/cm\s*\/\s*s[²2]|cm\s*[·.]?\s*s[⁻-]²/g, 'centimeters per second squared'],
  [/m\s*\/\s*s|m\s*[·.]?\s*s[⁻-]¹|m\s*[·.]?\s*s\^-1/g, 'meters per second'],
  [/cm\s*\/\s*s|cm\s*[·.]?\s*s[⁻-]¹/g, 'centimeters per second'],
  [/km\s*\/\s*h(?:r)?|km\s*[·.]?\s*h[⁻-]¹|kmph/gi, 'kilometers per hour'],
  [/kg\s*[·.]?\s*m\s*\/\s*s|kg\s*[·.]?\s*m\s*s[⁻-]¹/g, 'kilogram meters per second'],
  [/kg\s*\/\s*m[³3]|kg\s*[·.]?\s*m[⁻-]³|kg\s*m\^-3/g, 'kilograms per cubic meter'],
  [/g\s*\/\s*cm[³3]|g\s*[·.]?\s*cm[⁻-]³|g\s*cm\^-3/g, 'grams per cubic centimeter'],
  [/g\s*\/\s*mol|g\s*[·.]?\s*mol[⁻-]¹/g, 'grams per mole'],
  [/kJ\s*\/\s*mol|kJ\s*[·.]?\s*mol[⁻-]¹/g, 'kilojoules per mole'],
  [/J\s*\/\s*mol\s*[·.]?\s*K|J\s*[·.]?\s*K[⁻-]¹\s*mol[⁻-]¹/g, 'joules per mole per kelvin'],
  [/J\s*\/\s*kg\s*[·.]?\s*K|J\s*[·.]?\s*kg[⁻-]¹\s*K[⁻-]¹/g, 'joules per kilogram per kelvin'],
  [/mol\s*\/\s*L|mol\s*[·.]?\s*L[⁻-]¹|mol\s*\/\s*dm[³3]/g, 'moles per liter'],
  [/N\s*\/\s*m[²2]|N\s*[·.]?\s*m[⁻-]²/g, 'newtons per square meter'],
  [/N\s*[·.]\s*m\b/g, 'newton meters'],
  [/\b([0-9.]+)\s*(?:m²|m\^2)(?![a-zA-Z0-9])/g, '$1 square meters'],
  [/\b([0-9.]+)\s*(?:cm²|cm\^2)(?![a-zA-Z0-9])/g, '$1 square centimeters'],
  [/\b([0-9.]+)\s*(?:m³|m\^3)(?![a-zA-Z0-9])/g, '$1 cubic meters'],
  [/\b([0-9.]+)\s*(?:cm³|cm\^3)(?![a-zA-Z0-9])/g, '$1 cubic centimeters'],
  [/E°\s*([a-zA-Z]+)/g, 'E naught $1'],
  [/E°/g, 'E naught'],
  [/ΔH°/g, 'delta H naught'],
  [/ΔG°/g, 'delta G naught'],
  [/ΔS°/g, 'delta S naught'],
  [/°C\b/g, ' degrees Celsius'],
  [/°F\b/g, ' degrees Fahrenheit'],
  [/°/g, ' degrees'],
  [/Å/g, ' Angstrom'],
  [/\b([0-9.]+)\s*MeV\b/g, '$1 mega electron volts'],
  [/\b([0-9.]+)\s*keV\b/g, '$1 kilo electron volts'],
  [/\b([0-9.]+)\s*eV\b/g, '$1 electron volts'],
  [/\b([0-9.]+)\s*kWh\b/g, '$1 kilowatt hours'],
  [/\b([0-9.]+)\s*μF\b/g, '$1 microfarads'],
  [/\b([0-9.]+)\s*mA\b/g, '$1 milliamperes'],
  [/\b([0-9.]+)\s*kΩ\b/g, '$1 kilo ohms'],
  [/\b([0-9.]+)\s*Ω\b/g, '$1 ohms'],
  [/\b([0-9.]+)\s*MHz\b/g, '$1 megahertz'],
  [/\b([0-9.]+)\s*Hz\b/g, '$1 hertz'],
  [/\b([0-9.]+)\s*nm\b/g, '$1 nanometers'],
  [/\b([0-9.]+)\s*pm\b/g, '$1 picometers'],
  [/\b([0-9.]+)\s*mmHg\b/g, '$1 millimeters of mercury'],
  [/\b([0-9.]+)\s*atm\b/g, '$1 atmospheres'],
  [/\b([0-9.]+)\s*kPa\b/g, '$1 kilopascals'],
  [/\b([0-9.]+)\s*Pa\b/g, '$1 pascals'],
  [/\b([0-9.]+)\s*kg\b/g, '$1 kilograms'],
  [/\b([0-9.]+)\s*cm\b/g, '$1 centimeters'],
  [/\b([0-9.]+)\s*mm\b/g, '$1 millimeters'],
  [/\b([0-9.]+)\s*km\b/g, '$1 kilometers'],
  [/\b([0-9.]+)\s*mol\b/g, '$1 moles'],
  [/\b([0-9.]+)\s*M\b/g, '$1 molar'],
  [/\bs[⁻-]¹(?![a-zA-Z0-9])/g, 'per second'],
];

const STANDALONE_ELEMENTS = {
  K: 'potassium',
  Na: 'sodium',
  Ca: 'calcium',
  Fe: 'iron',
  Cu: 'copper',
  Zn: 'zinc',
  Mg: 'magnesium',
  Al: 'aluminium',
  Ag: 'silver',
  Au: 'gold',
  Hg: 'mercury',
  Pb: 'lead',
  Li: 'lithium',
  Ba: 'barium',
  Cl: 'chlorine',
  Br: 'bromine',
};

function _convertUnicodeScripts(text) {
  let s = String(text || '');
  s = s.replace(/[₀₁₂₃₄₅₆₇₈₉ₐₑₚₓₙ]+/g, (m) =>
    m.split('').map((ch) => SUBSCRIPT_MAP[ch] || ch).join('')
  );
  s = s.replace(/([⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻ⁿˣ]+)/g, (m) => {
    const ascii = m.split('').map((ch) => SUPERSCRIPT_MAP[ch] || ch).join('');
    return `^${ascii}`;
  });
  return s;
}

function normalizeScientificSpeech(rawText) {
  let s = String(rawText || '').trim();
  if (!s) return '';

  s = s
    .replace(/[*_`#]/g, ' ')
    .replace(/\|/g, ', ')
    .replace(/\u2011/g, '-')
    .replace(/(^|\s)[\u2013\u2014−-]([IMR])(?=\s|\b|[.,;:])/g, '$1minus $2')
    .replace(/(^|\s)\+([IMR])(?=\s|\b|[.,;:])/g, '$1plus $2')
    .replace(/(^|\s)[\u2013\u2014−-](COOH|OH|NO₂|NO2|CH₃|CH3|NH₂|NH2|CHO|CN)\b/g, '$1$2')
    .replace(/([\u2013\u2014-])(?=\d)/g, (m, dash, offset) => {
      const prev = offset > 0 ? s[offset - 1] : '';
      return !prev || /[\s=(+\[,]/.test(prev) ? '-' : ' ';
    })
    .replace(/\s[\u2013\u2014]\s/g, ', ')
    .replace(/[\u2013\u2014]/g, ' ');

  s = s.replace(/\(([a-dA-D])\)/g, (_, l) => `Option ${l.toUpperCase()}, `);

  // Ions & compounds (allow leading digit stoichiometry like 2KOH, 2H₂O, 3OH⁻)
  for (const [pat, rep] of ION_REPLACEMENTS) {
    s = s.replace(pat, (match, ...args) => {
      const offset = typeof args[args.length - 2] === 'number' ? args[args.length - 2] : 0;
      const prev = offset > 0 ? s[offset - 1] : '';
      return prev && /\d/.test(prev) ? ` ${rep}` : rep;
    });
  }
  for (const [pat, rep] of CHEMICAL_COMPOUNDS) {
    s = s.replace(pat, (match, ...args) => {
      const offset = typeof args[args.length - 2] === 'number' ? args[args.length - 2] : 0;
      const prev = offset > 0 ? s[offset - 1] : '';
      if (prev && /[a-zA-Z]/.test(prev)) return match;
      return prev && /\d/.test(prev) ? ` ${rep}` : rep;
    });
  }

  // Units BEFORE generic powers/slashes
  for (const [pat, rep] of UNIT_REPLACEMENTS) s = s.replace(pat, rep);

  // Equilibrium constants (Ka, Kb, Kp, Kc, pKa, pH) and physics subscripted vars
  for (const [pat, rep] of EQUILIBRIUM_AND_VARS) s = s.replace(pat, rep);

  // Standalone elements in reaction contexts (e.g. "2K +", "K (s)", "Na +")
  s = s.replace(
    /(^|[\s(+→⇌])(\d*)(K|Na|Ca|Fe|Cu|Zn|Mg|Al|Ag|Au|Hg|Pb|Li|Ba|Cl|Br)(?=\s*(?:\+|\-|→|⇌|\((?:s|l|g|aq)\)|$|[.,;]))/g,
    (full, pre, coeff, sym) => {
      const name = STANDALONE_ELEMENTS[sym];
      if (!name) return full;
      return `${pre}${coeff ? `${coeff} ` : ''}${name}`;
    }
  );
  s = s.replace(/\b(element|metal|atom|symbol)\s+(K|Na|Ca|Fe|Cu|Zn|Mg|Al|Ag|Au|Hg|Pb|Li|Ba)\b/gi, (_, noun, sym) => {
    const key = sym.charAt(0).toUpperCase() + sym.slice(1).toLowerCase();
    const name = STANDALONE_ELEMENTS[key] || sym;
    return `${noun} ${name}`;
  });

  // Remaining super/subscripts & powers
  s = _convertUnicodeScripts(s);
  s = s.replace(/\b([a-zA-Z0-9]+)\^2\b/g, '$1 squared');
  s = s.replace(/\b([a-zA-Z0-9]+)\^3\b/g, '$1 cubed');
  s = s.replace(/([a-zA-Z0-9)]+)\^([+-]?[a-zA-Z0-9]+)/g, (_, base, exp) => {
    const cleanExp = exp.replace(/^-/, 'minus ').replace(/^\+/, 'plus ');
    return `${base} to the power ${cleanExp}`;
  });

  // Math operators & Greek letters
  s = s
    .replace(/⇌|⇄/g, ' is in equilibrium with ')
    .replace(/→|⟶/g, ' gives ')
    .replace(/±/g, ' plus or minus ')
    .replace(/×/g, ' multiplied by ')
    .replace(/÷/g, ' divided by ')
    .replace(/≠/g, ' is not equal to ')
    .replace(/≈/g, ' is approximately equal to ')
    .replace(/∝/g, ' is directly proportional to ')
    .replace(/≤/g, ' is less than or equal to ')
    .replace(/≥/g, ' is greater than or equal to ')
    .replace(/=/g, ' equals ')
    .replace(/√/g, ' square root of ')
    .replace(/Δ/g, ' delta ')
    .replace(/π/g, ' pi ')
    .replace(/λ/g, ' lambda ')
    .replace(/α/g, ' alpha ')
    .replace(/β/g, ' beta ')
    .replace(/γ/g, ' gamma ')
    .replace(/θ/g, ' theta ')
    .replace(/ω/g, ' omega ')
    .replace(/Ω/g, ' ohm ')
    .replace(/μ/g, ' micro ')
    .replace(/ν/g, ' nu ')
    .replace(/σ/g, ' sigma ')
    .replace(/ρ/g, ' rho ')
    .replace(/τ/g, ' tau ')
    .replace(/φ/g, ' phi ')
    .replace(/ε/g, ' epsilon ')
    .replace(/η/g, ' eta ')
    .replace(/−/g, ' minus ')
    .replace(/(\d|[a-zA-Z])\s+-\s+(?=\d|[a-zA-Z](?:\s|$|[.,;)=]))/g, '$1 minus ')
    .replace(/\s-\s+(?=[a-z]{2,})/g, ', ');

  return s.replace(/\s+/g, ' ').trim();
}

module.exports = { normalizeScientificSpeech };
