import 'package:flutter/material.dart';

class NaAiBiologyDiagram extends StatelessWidget {
  const NaAiBiologyDiagram({
    super.key,
    required this.diagramId,
    this.caption,
  });

  final String diagramId;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    Widget body;
    switch (diagramId) {
      case 'taxonomic_hierarchy':
        body = _buildTaxonomicHierarchy();
        break;
      case 'binomial_nomenclature':
        body = _buildBinomialNomenclature();
        break;
      case 'living_characteristics_flowchart':
        body = _buildLivingCharacteristics();
        break;
      case 'chloroplast_structure':
        body = _buildChloroplast();
        break;
      case 'photosynthesis_light_dark_reaction':
        body = _buildPhotosynthesis();
        break;
      default:
        body = _buildTaxonomicHierarchy();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0B1120),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFF5A00).withValues(alpha: 0.45)),
      ),
      child: Column(
        children: [
          body,
          if (caption != null && caption!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              caption!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFFFA66B),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTaxonomicHierarchy() {
    const ranks = [
      ('Kingdom', 'Highest • Broadest • Least common traits', Color(0xFFFF5A00)),
      ('Phylum / Division', 'Classes with common features (e.g. Chordata)', Color(0xFFEA580C)),
      ('Class', 'Related orders (e.g. Mammalia)', Color(0xFFD97706)),
      ('Order', 'Assemblage of families (e.g. Primata)', Color(0xFF0284C7)),
      ('Family', 'Related genera (e.g. Hominidae / Solanaceae)', Color(0xFF2563EB)),
      ('Genus', 'Closely related species (e.g. Homo / Mangifera)', Color(0xFF7C3AED)),
      ('Species', 'Lowest • Basic unit • Most common traits', Color(0xFF059669)),
    ];
    return Column(
      children: [
        for (int i = 0; i < ranks.length; i++) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: ranks[i].$3.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: ranks[i].$3.withValues(alpha: 0.65)),
            ),
            child: Row(
              children: [
                Text(
                  ranks[i].$1,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    ranks[i].$2,
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ),
              ],
            ),
          ),
          if (i < ranks.length - 1)
            const Icon(Icons.arrow_upward_rounded, size: 15, color: Color(0xFFFFA66B)),
        ],
      ],
    );
  }

  Widget _buildBinomialNomenclature() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _pillBox('Mangifera', 'Generic Name\n(Capital First Letter)', const Color(0xFFFF5A00)),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Text('+', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            Expanded(
              child: _pillBox('indica', 'Specific Epithet\n(Small First Letter)', const Color(0xFF0EA5E9)),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Text('+', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            Expanded(
              child: _pillBox('Linn.', 'Author\n(Roman Letters)', const Color(0xFF10B981)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        const Text(
          'Latin origin • Printed in Italics • Separately underlined when handwritten',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, fontSize: 11.5),
        ),
      ],
    );
  }

  Widget _buildLivingCharacteristics() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        _tagChip('Growth (Non-defining)', const Color(0xFFF59E0B)),
        _tagChip('Reproduction (Non-defining)', const Color(0xFFF59E0B)),
        _tagChip('Metabolism (Defining ✓)', const Color(0xFF10B981)),
        _tagChip('Cellular Organisation (Defining ✓)', const Color(0xFF10B981)),
        _tagChip('Consciousness (Defining ✓)', const Color(0xFF10B981)),
      ],
    );
  }

  Widget _buildChloroplast() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        _tagChip('Outer & Inner Membrane', const Color(0xFF0EA5E9)),
        _tagChip('Stroma (Dark Reaction / Calvin Cycle)', const Color(0xFF8B5CF6)),
        _tagChip('Grana / Thylakoids (Light Reaction)', const Color(0xFF10B981)),
        _tagChip('Stroma Lamellae + 70S Ribosomes + Circular DNA', const Color(0xFFFF5A00)),
      ],
    );
  }

  Widget _buildPhotosynthesis() {
    return Row(
      children: [
        Expanded(child: _pillBox('Light Reaction', 'Grana / Thylakoid\nProduces ATP + NADPH', const Color(0xFFF59E0B))),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6),
          child: Icon(Icons.arrow_forward_rounded, color: Colors.white),
        ),
        Expanded(child: _pillBox('Calvin Cycle', 'Stroma (RuBisCO)\nFixes CO₂ → Glucose', const Color(0xFF10B981))),
      ],
    );
  }

  Widget _pillBox(String title, String sub, Color color) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Column(
        children: [
          Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
          const SizedBox(height: 4),
          Text(sub, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
        ],
      ),
    );
  }

  Widget _tagChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
    );
  }
}

