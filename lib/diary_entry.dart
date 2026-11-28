// One diary record: photo + GPS + caption
class DiaryEntry {
  final String photoPath;
  final DateTime timestamp;
  final double latitude;
  final double longitude;
  final String caption;

  DiaryEntry({
    required this.photoPath,
    required this.timestamp,
    required this.latitude,
    required this.longitude,
    required this.caption,
  });

  // Object -> Map (for jsonEncode)
  Map<String, dynamic> toJson() {
    return {
      'photoPath': photoPath,
      'timestamp': timestamp.toIso8601String(),
      'latitude': latitude,
      'longitude': longitude,
      'caption': caption,
    };
  }

  // Map (from jsonDecode) -> Object
  factory DiaryEntry.fromJson(Map<String, dynamic> json) {
    return DiaryEntry(
      photoPath: json['photoPath'] as String,
      timestamp: DateTime.parse(json['timestamp'] as String),
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      caption: json['caption'] as String,
    );
  }
}
