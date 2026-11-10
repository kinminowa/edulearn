class LearningCharacter {
  const LearningCharacter(this.id, this.name);
  final String id;
  final String name;
  bool get hasStandaloneModel => all.any((character) => character.id == id);
  String get homeModelAsset => hasStandaloneModel
      ? 'assets/models/${id}_updated_home_v1.glb'
      : 'assets/backgrounds/3d/$id.glb';
  String get modelAsset => hasStandaloneModel
      ? 'assets/models/${id}_updated_v1.glb'
      : 'assets/models/${id}_gameplay_v1.glb';
  String get gameplayModelUrl => '../${modelAsset.substring('assets/'.length)}';
  String get markerAsset => hasStandaloneModel
      ? 'assets/images/${id}_updated_v1_marker.png'
      : 'assets/images/home_characters/portraits/$id.png';
  String get previewMarkerUrl =>
      '../../${markerAsset.substring('assets/'.length)}';
  static const all = [
    LearningCharacter('rizal', 'Jose Rizal'),
    LearningCharacter('gabriela', 'Gabriela Silang'),
    LearningCharacter('andres', 'Andres Bonifacio'),
    LearningCharacter('melchora', 'Melchora Aquino'),
  ];
  /// Every student starts with this character (matches the server engine).
  static const defaultId = 'andres';
  static LearningCharacter? find(String? id) {
    for (final character in supported) {
      if (character.id == id) return character;
    }
    return null;
  }

  // Keep the original onboarding choices; Home controls the larger roster's unlocks.
  static const supported = [
    ...all,
    LearningCharacter('emilio_jacinto', 'Emilio Jacinto'),
    LearningCharacter('emilio_aguinaldo', 'Emilio Aguinaldo'),
    LearningCharacter('apolinario_mabini', 'Apolinario Mabini'),
    LearningCharacter('antonio_luna', 'Antonio Luna'),
    LearningCharacter('gregorio_del_pilar', 'Gregorio del Pilar'),
    LearningCharacter('manuel_quezon', 'Manuel L. Quezon'),
    LearningCharacter('sergio_osmena', 'Sergio Osmeña'),
    LearningCharacter('josefa_llanes_escoda', 'Josefa Llanes Escoda'),
    LearningCharacter('jose_abad_santos', 'José Abad Santos'),
    LearningCharacter('manuel_roxas', 'Manuel Roxas'),
    LearningCharacter('elpidio_quirino', 'Elpidio Quirino'),
    LearningCharacter('ramon_magsaysay', 'Ramon Magsaysay'),
    LearningCharacter('carlos_garcia', 'Carlos P. Garcia'),
    LearningCharacter('diosdado_macapagal', 'Diosdado Macapagal'),
  ];
}
