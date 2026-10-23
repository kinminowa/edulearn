class LearningCharacter {
  const LearningCharacter(this.id, this.name);
  final String id;
  final String name;
  String get homeModelAsset => 'assets/models/${id}_updated_home_v1.glb';
  String get modelAsset => 'assets/models/${id}_updated_v1.glb';
  String get markerAsset => 'assets/images/${id}_updated_v1_marker.png';
  static const all = [
    LearningCharacter('rizal', 'Jose Rizal'),
    LearningCharacter('gabriela', 'Gabriela Silang'),
    LearningCharacter('andres', 'Andres Bonifacio'),
    LearningCharacter('melchora', 'Melchora Aquino'),
  ];
  static LearningCharacter? find(String? id) {
    for (final character in all) {
      if (character.id == id) return character;
    }
    return null;
  }
}
