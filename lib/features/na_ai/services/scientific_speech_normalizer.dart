/// Normalizes scientific text (chemical reactions, element symbols, equilibrium constants,
/// powers/exponents, math operators, Greek symbols, and physics/chemistry units) into
/// crisp, unambiguous spoken Indian English for TTS engines.
class ScientificSpeechNormalizer {
  static const _supMap = {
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

  static const _subMap = {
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

  static const _elements = {
    'K': 'potassium',
    'Na': 'sodium',
    'Ca': 'calcium',
    'Fe': 'iron',
    'Cu': 'copper',
    'Zn': 'zinc',
    'Mg': 'magnesium',
    'Al': 'aluminium',
    'Ag': 'silver',
    'Au': 'gold',
    'Hg': 'mercury',
    'Pb': 'lead',
    'Li': 'lithium',
    'Ba': 'barium',
    'Cl': 'chlorine',
    'Br': 'bromine',
  };

  static String _replaceChemicalList(String input, List<(String, String)> rules) {
    var s = input;
    for (final (pattern, rep) in rules) {
      final re = RegExp(pattern);
      s = s.replaceAllMapped(re, (m) {
        final idx = m.start;
        final prev = idx > 0 ? s[idx - 1] : '';
        if (prev.isNotEmpty && RegExp(r'[a-zA-Z]').hasMatch(prev)) {
          return m[0]!;
        }
        return (prev.isNotEmpty && RegExp(r'\d').hasMatch(prev)) ? ' $rep' : rep;
      });
    }
    return s;
  }

  static String normalize(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return '';

    s = s
        .replaceAll(RegExp(r'[*_`#]'), ' ')
        .replaceAll('|', ', ')
        .replaceAll('‑', '-')
        .replaceAllMapped(RegExp(r'(^|[\s=(+\[,])[\u2013\u2014](?=\d)'), (m) => '${m[1]}-')
        .replaceAll(' – ', ', ')
        .replaceAll(' — ', ', ')
        .replaceAll('–', ', ')
        .replaceAll('—', ', ');

    // Options
    s = s.replaceAllMapped(
      RegExp(r'\(([a-dA-D])\)'),
      (m) => 'Option ${m.group(1)!.toUpperCase()}, ',
    );

    // Ions
    s = _replaceChemicalList(s, const [
      (r'Fe[³3][⁺+]', 'iron 3 plus ion'),
      (r'Fe[²2][⁺+]', 'iron 2 plus ion'),
      (r'Cu[²2][⁺+]', 'copper 2 plus ion'),
      (r'Ca[²2][⁺+]', 'calcium 2 plus ion'),
      (r'Mg[²2][⁺+]', 'magnesium 2 plus ion'),
      (r'Zn[²2][⁺+]', 'zinc 2 plus ion'),
      (r'Al[³3][⁺+]', 'aluminium 3 plus ion'),
      (r'NH[₄4][⁺+]', 'ammonium ion'),
      (r'SO[₄4][²2][⁻-]|SO4--', 'sulfate 2 minus ion'),
      (r'CO[₃3][²2][⁻-]|CO3--', 'carbonate 2 minus ion'),
      (r'NO[₃3][⁻-]', 'nitrate ion'),
      (r'OH[⁻-]', 'hydroxide ion'),
      (r'Cl[⁻-]', 'chloride ion'),
      (r'Br[⁻-]', 'bromide ion'),
      (r'K[⁺+]', 'potassium ion'),
      (r'Na[⁺+]', 'sodium ion'),
      (r'H[⁺+]', 'H plus ion'),
      (r'e[⁻-]', 'electron'),
    ]);

    // Chemical compounds
    s = _replaceChemicalList(s, const [
      (r'KMnO[₄4](?![a-zA-Z0-9₀-₉])', 'potassium permanganate'),
      (r'K[₂2]Cr[₂2]O[₇7](?![a-zA-Z0-9₀-₉])', 'potassium dichromate'),
      (r'K[₂2]SO[₄4](?![a-zA-Z0-9₀-₉])', 'potassium sulfate'),
      (r'K[₂2]CO[₃3](?![a-zA-Z0-9₀-₉])', 'potassium carbonate'),
      (r'KHCO[₃3](?![a-zA-Z0-9₀-₉])', 'potassium bicarbonate'),
      (r'KNO[₃3](?![a-zA-Z0-9₀-₉])', 'potassium nitrate'),
      (r'KOH(?![a-zA-Z0-9₀-₉])', 'potassium hydroxide'),
      (r'KCl(?![a-zA-Z0-9₀-₉])', 'potassium chloride'),
      (r'KBr(?![a-zA-Z0-9₀-₉])', 'potassium bromide'),
      (r'KI(?![a-zA-Z0-9₀-₉])', 'potassium iodide'),
      (r'Na[₂2]CO[₃3](?![a-zA-Z0-9₀-₉])', 'sodium carbonate'),
      (r'NaHCO[₃3](?![a-zA-Z0-9₀-₉])', 'sodium bicarbonate'),
      (r'Na[₂2]SO[₄4](?![a-zA-Z0-9₀-₉])', 'sodium sulfate'),
      (r'NaOH(?![a-zA-Z0-9₀-₉])', 'sodium hydroxide'),
      (r'NaCl(?![a-zA-Z0-9₀-₉])', 'sodium chloride'),
      (r'Ca\(OH\)[₂2](?![a-zA-Z0-9₀-₉])', 'calcium hydroxide'),
      (r'CaCO[₃3](?![a-zA-Z0-9₀-₉])', 'calcium carbonate'),
      (r'CaSO[₄4](?![a-zA-Z0-9₀-₉])', 'calcium sulfate'),
      (r'CaO(?![a-zA-Z0-9₀-₉])', 'calcium oxide'),
      (r'CaCl[₂2](?![a-zA-Z0-9₀-₉])', 'calcium chloride'),
      (r'Mg\(OH\)[₂2](?![a-zA-Z0-9₀-₉])', 'magnesium hydroxide'),
      (r'MgSO[₄4](?![a-zA-Z0-9₀-₉])', 'magnesium sulfate'),
      (r'MgCl[₂2](?![a-zA-Z0-9₀-₉])', 'magnesium chloride'),
      (r'MgO(?![a-zA-Z0-9₀-₉])', 'magnesium oxide'),
      (r'Fe\(OH\)[₃3](?![a-zA-Z0-9₀-₉])', 'ferric hydroxide'),
      (r'Fe\(OH\)[₂2](?![a-zA-Z0-9₀-₉])', 'ferrous hydroxide'),
      (r'Fe[₂2]O[₃3](?![a-zA-Z0-9₀-₉])', 'ferric oxide'),
      (r'Fe[₃3]O[₄4](?![a-zA-Z0-9₀-₉])', 'iron oxide'),
      (r'FeSO[₄4](?![a-zA-Z0-9₀-₉])', 'ferrous sulfate'),
      (r'FeCl[₃3](?![a-zA-Z0-9₀-₉])', 'ferric chloride'),
      (r'Cu\(OH\)[₂2](?![a-zA-Z0-9₀-₉])', 'copper hydroxide'),
      (r'CuSO[₄4](?![a-zA-Z0-9₀-₉])', 'copper sulfate'),
      (r'CuO(?![a-zA-Z0-9₀-₉])', 'copper oxide'),
      (r'ZnSO[₄4](?![a-zA-Z0-9₀-₉])', 'zinc sulfate'),
      (r'Al\(OH\)[₃3](?![a-zA-Z0-9₀-₉])', 'aluminium hydroxide'),
      (r'AgNO[₃3](?![a-zA-Z0-9₀-₉])', 'silver nitrate'),
      (r'AgCl(?![a-zA-Z0-9₀-₉])', 'silver chloride'),
      (r'H[₂2]SO[₄4](?![a-zA-Z0-9₀-₉])', 'sulfuric acid'),
      (r'HNO[₃3](?![a-zA-Z0-9₀-₉])', 'nitric acid'),
      (r'H[₃3]PO[₄4](?![a-zA-Z0-9₀-₉])', 'phosphoric acid'),
      (r'CH[₃3]COOH(?![a-zA-Z0-9₀-₉])', 'acetic acid'),
      (r'C[₂2]H[₅5]OH(?![a-zA-Z0-9₀-₉])', 'ethanol'),
      (r'C[₆6]H[₁1][₂2]O[₆6](?![a-zA-Z0-9₀-₉])', 'glucose'),
      (r'HCl(?![a-zA-Z0-9₀-₉])', 'H C L'),
      (r'H[₂2]O[₂2](?![a-zA-Z0-9₀-₉])', 'hydrogen peroxide'),
      (r'H[₂2]O(?![a-zA-Z0-9₀-₉])', 'H 2 O'),
      (r'CO[₂2](?![a-zA-Z0-9₀-₉])', 'C O 2'),
      (r'SO[₂2](?![a-zA-Z0-9₀-₉])', 'S O 2'),
      (r'SO[₃3](?![a-zA-Z0-9₀-₉])', 'S O 3'),
      (r'NO[₂2](?![a-zA-Z0-9₀-₉])', 'N O 2'),
      (r'NH[₃3](?![a-zA-Z0-9₀-₉])', 'ammonia'),
      (r'CH[₄4](?![a-zA-Z0-9₀-₉])', 'methane'),
      (r'H[₂2](?![a-zA-Z0-9₀-₉])', 'H 2'),
      (r'O[₂2](?![a-zA-Z0-9₀-₉])', 'O 2'),
      (r'N[₂2](?![a-zA-Z0-9₀-₉])', 'N 2'),
      (r'Cl[₂2](?![a-zA-Z0-9₀-₉])', 'C L 2'),
      (r'Br[₂2](?![a-zA-Z0-9₀-₉])', 'B R 2'),
      (r'I[₂2](?![a-zA-Z0-9₀-₉])', 'I 2'),
      (r'F[₂2](?![a-zA-Z0-9₀-₉])', 'F 2'),
    ]);

    // Units before generic exponents/slashes
    final units = <(RegExp, String)>[
      (RegExp(r'm\s*/\s*s[²2]|m\s*[·.]?\s*s[⁻-]²|m\s*[·.]?\s*s\^-?2'), 'meters per second squared'),
      (RegExp(r'cm\s*/\s*s[²2]|cm\s*[·.]?\s*s[⁻-]²'), 'centimeters per second squared'),
      (RegExp(r'm\s*/\s*s|m\s*[·.]?\s*s[⁻-]¹|m\s*[·.]?\s*s\^-1'), 'meters per second'),
      (RegExp(r'cm\s*/\s*s|cm\s*[·.]?\s*s[⁻-]¹'), 'centimeters per second'),
      (RegExp(r'km\s*/\s*h(?:r)?|km\s*[·.]?\s*h[⁻-]¹|kmph', caseSensitive: false), 'kilometers per hour'),
      (RegExp(r'kg\s*[·.]?\s*m\s*/\s*s|kg\s*[·.]?\s*m\s*s[⁻-]¹'), 'kilogram meters per second'),
      (RegExp(r'kg\s*/\s*m[³3]|kg\s*[·.]?\s*m[⁻-]³|kg\s*m\^-3'), 'kilograms per cubic meter'),
      (RegExp(r'g\s*/\s*cm[³3]|g\s*[·.]?\s*cm[⁻-]³|g\s*cm\^-3'), 'grams per cubic centimeter'),
      (RegExp(r'g\s*/\s*mol|g\s*[·.]?\s*mol[⁻-]¹'), 'grams per mole'),
      (RegExp(r'kJ\s*/\s*mol|kJ\s*[·.]?\s*mol[⁻-]¹'), 'kilojoules per mole'),
      (RegExp(r'J\s*/\s*mol\s*[·.]?\s*K|J\s*[·.]?\s*K[⁻-]¹\s*mol[⁻-]¹'), 'joules per mole per kelvin'),
      (RegExp(r'J\s*/\s*kg\s*[·.]?\s*K|J\s*[·.]?\s*kg[⁻-]¹\s*K[⁻-]¹'), 'joules per kilogram per kelvin'),
      (RegExp(r'mol\s*/\s*L|mol\s*[·.]?\s*L[⁻-]¹|mol\s*/\s*dm[³3]'), 'moles per liter'),
      (RegExp(r'N\s*/\s*m[²2]|N\s*[·.]?\s*m[⁻-]²'), 'newtons per square meter'),
      (RegExp(r'N\s*[·.]\s*m\b'), 'newton meters'),
      (RegExp(r'E°\s*([a-zA-Z]+)'), 'E naught '),
      (RegExp(r'E°(?![CF])'), 'E naught'),
      (RegExp(r'ΔH°'), 'delta H naught'),
      (RegExp(r'ΔG°'), 'delta G naught'),
      (RegExp(r'ΔS°'), 'delta S naught'),
      (RegExp(r'°C\b'), ' degrees Celsius'),
      (RegExp(r'°F\b'), ' degrees Fahrenheit'),
      (RegExp(r'°'), ' degrees'),
      (RegExp(r'Å'), ' Angstrom'),
      (RegExp(r'\bs[⁻-]¹(?![a-zA-Z0-9])'), 'per second'),
    ];
    for (final (pat, rep) in units) {
      s = s.replaceAll(pat, rep);
    }

    // Numeric + unit patterns
    s = s
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*(?:m²|m\^2)(?![a-zA-Z0-9])'), (m) => '${m[1]} square meters')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*(?:cm²|cm\^2)(?![a-zA-Z0-9])'), (m) => '${m[1]} square centimeters')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*(?:m³|m\^3)(?![a-zA-Z0-9])'), (m) => '${m[1]} cubic meters')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*(?:cm³|cm\^3)(?![a-zA-Z0-9])'), (m) => '${m[1]} cubic centimeters')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*MeV\b'), (m) => '${m[1]} mega electron volts')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*keV\b'), (m) => '${m[1]} kilo electron volts')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*eV\b'), (m) => '${m[1]} electron volts')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*kWh\b'), (m) => '${m[1]} kilowatt hours')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*μF\b'), (m) => '${m[1]} microfarads')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*mA\b'), (m) => '${m[1]} milliamperes')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*kΩ\b'), (m) => '${m[1]} kilo ohms')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*Ω\b'), (m) => '${m[1]} ohms')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*MHz\b'), (m) => '${m[1]} megahertz')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*Hz\b'), (m) => '${m[1]} hertz')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*nm\b'), (m) => '${m[1]} nanometers')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*pm\b'), (m) => '${m[1]} picometers')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*mmHg\b'), (m) => '${m[1]} millimeters of mercury')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*atm\b'), (m) => '${m[1]} atmospheres')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*kPa\b'), (m) => '${m[1]} kilopascals')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*Pa\b'), (m) => '${m[1]} pascals')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*kg\b'), (m) => '${m[1]} kilograms')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*cm\b'), (m) => '${m[1]} centimeters')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*mm\b'), (m) => '${m[1]} millimeters')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*km\b'), (m) => '${m[1]} kilometers')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*mol\b'), (m) => '${m[1]} moles')
        .replaceAllMapped(RegExp(r'\b([0-9.]+)\s*M\b'), (m) => '${m[1]} molar');

    // Equilibrium constants & physics subscripts (Ka -> K A, NEVER "kaa")
    s = s
        .replaceAll(RegExp(r'\bpK_?a(?![a-zA-Z0-9])|pKₐ'), 'p K A')
        .replaceAll(RegExp(r'\bpK_?b(?![a-zA-Z0-9])'), 'p K B')
        .replaceAll(RegExp(r'\bpK_?w(?![a-zA-Z0-9])'), 'p K W')
        .replaceAll(RegExp(r'\bpOH\b'), 'p O H')
        .replaceAll(RegExp(r'\bpH\b'), 'p H')
        .replaceAll(RegExp(r'\bK_?sp\b'), 'K S P')
        .replaceAll(RegExp(r'\bK_?a(?![a-zA-Z0-9])|Kₐ'), 'K A')
        .replaceAll(RegExp(r'\bK_?b\b'), 'K B')
        .replaceAll(RegExp(r'\bK_?p(?![a-zA-Z0-9])|Kₚ'), 'K P')
        .replaceAll(RegExp(r'\bK_?c\b'), 'K C')
        .replaceAll(RegExp(r'\bK_?w\b'), 'K W')
        .replaceAll(RegExp(r'\bv_AB\b'), 'v A B')
        .replaceAll(RegExp(r'\bv_BA\b'), 'v B A')
        .replaceAll(RegExp(r'\bv_rel\b'), 'v relative')
        .replaceAll(RegExp(r'\bu_rel\b'), 'u relative')
        .replaceAll(RegExp(r'\ba_rel\b'), 'a relative')
        .replaceAll(RegExp(r'\bs_rel\b'), 's relative')
        .replaceAll(RegExp(r'\bg_eff\b'), 'g effective')
        .replaceAllMapped(
          RegExp(r'\b([a-zA-Z])_([A-Za-z0-9]+)\b'),
          (m) => '${m[1]} ${m[2]!.split('').join(' ')}',
        );

    // Standalone elements in reaction contexts
    s = s.replaceAllMapped(
      RegExp(r'(^|[\s(+→⇌])(\d*)(K|Na|Ca|Fe|Cu|Zn|Mg|Al|Ag|Au|Hg|Pb|Li|Ba|Cl|Br)(?=\s*(?:\+|\-|→|⇌|\((?:s|l|g|aq)\)|$|[.,;]))'),
      (m) {
        final name = _elements[m[3]!];
        if (name == null) return m[0]!;
        final coeff = m[2] ?? '';
        return '${m[1]}${coeff.isNotEmpty ? '$coeff ' : ''}$name';
      },
    );
    s = s.replaceAllMapped(
      RegExp(r'\b(element|metal|atom|symbol)\s+(K|Na|Ca|Fe|Cu|Zn|Mg|Al|Ag|Au|Hg|Pb|Li|Ba)\b', caseSensitive: false),
      (m) {
        final sym = m[2]!;
        final key = sym[0].toUpperCase() + sym.substring(1).toLowerCase();
        return '${m[1]} ${_elements[key] ?? sym}';
      },
    );

    // Subscripts -> ASCII
    s = s.replaceAllMapped(
      RegExp(r'[₀₁₂₃₄₅₆₇₈₉ₐₑₚₓₙ]+'),
      (m) => m[0]!.split('').map((c) => _subMap[c] ?? c).join(''),
    );
    // Superscripts -> ^...
    s = s.replaceAllMapped(
      RegExp(r'[⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻ⁿˣ]+'),
      (m) => '^${m[0]!.split('').map((c) => _supMap[c] ?? c).join('')}',
    );

    // Speak powers cleanly
    s = s
        .replaceAllMapped(RegExp(r'\b([a-zA-Z0-9]+)\^2\b'), (m) => '${m[1]} squared')
        .replaceAllMapped(RegExp(r'\b([a-zA-Z0-9]+)\^3\b'), (m) => '${m[1]} cubed')
        .replaceAllMapped(
          RegExp(r'([a-zA-Z0-9)]+)\^([+-]?[a-zA-Z0-9]+)'),
          (m) {
            final exp = m[2]!.replaceFirst(RegExp(r'^-'), 'minus ').replaceFirst(RegExp(r'^\+'), 'plus ');
            return '${m[1]} to the power $exp';
          },
        );

    // Math operators & Greek symbols
    s = s
        .replaceAll(RegExp(r'⇌|⇄'), ' is in equilibrium with ')
        .replaceAll(RegExp(r'→|⟶'), ' gives ')
        .replaceAll('±', ' plus or minus ')
        .replaceAll('×', ' multiplied by ')
        .replaceAll('÷', ' divided by ')
        .replaceAll('≠', ' is not equal to ')
        .replaceAll('≈', ' is approximately equal to ')
        .replaceAll('∝', ' is directly proportional to ')
        .replaceAll('≤', ' is less than or equal to ')
        .replaceAll('≥', ' is greater than or equal to ')
        .replaceAll('=', ' equals ')
        .replaceAll('√', ' square root of ')
        .replaceAll('Δ', ' delta ')
        .replaceAll('π', ' pi ')
        .replaceAll('λ', ' lambda ')
        .replaceAll('α', ' alpha ')
        .replaceAll('β', ' beta ')
        .replaceAll('γ', ' gamma ')
        .replaceAll('θ', ' theta ')
        .replaceAll('ω', ' omega ')
        .replaceAll('Ω', ' ohm ')
        .replaceAll('μ', ' micro ')
        .replaceAll('ν', ' nu ')
        .replaceAll('σ', ' sigma ')
        .replaceAll('ρ', ' rho ')
        .replaceAll('τ', ' tau ')
        .replaceAll('φ', ' phi ')
        .replaceAll('ε', ' epsilon ')
        .replaceAll('η', ' eta ')
        .replaceAll('−', ' minus ')
        .replaceAllMapped(
          RegExp(r'(\d|[a-zA-Z])\s+-\s+(?=\d|[a-zA-Z](?:\s|$|[.,;)=]))'),
          (m) => '${m[1]} minus ',
        )
        .replaceAll(RegExp(r'\s-\s+(?=[a-z]{2,})'), ', ');

    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}
