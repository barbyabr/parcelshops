// A placeholder for the JSON data structure from the Swift side
class Dimensions {
  final double length;
  final double width;
  final double height;
  Dimensions({required this.length, required this.width, required this.height});

  Dimensions.fromJson(Map<String, dynamic> json)
    : length = (json['length'] as num).toDouble(),
      width = (json['width'] as num).toDouble(),
      height = (json['height'] as num).toDouble();

  Map<String, dynamic> toJson() => {
    'length': length,
    'width': width,
    'height': height,
  };
}

/// Represents a geometric object identified by RoomPlan (e.g., a shelf, counter, or door).
class ScannedObject {
  final String id;
  final String type;
  final Dimensions dimensions;
  final List<double> transformMatrix;
  final String manualId; // The unique ID assigned by the user (sticker/barcode)
  final List<String> parcelIds;

  ScannedObject({
    required this.id,
    required this.type,
    required this.dimensions,
    required this.transformMatrix,
    this.manualId = '',
    this.parcelIds = const [],
  });

  factory ScannedObject.fromJson(Map<String, dynamic> json) {
    return ScannedObject(
      id: json['id'] as String,
      type: json['type'] as String,
      dimensions: Dimensions.fromJson(
        json['dimensions'] as Map<String, dynamic>,
      ),
      // Transform Matrix is typically a List of 16 doubles
      transformMatrix: (json['transformMatrix'] as List)
          .map((e) => (e as num).toDouble())
          .toList(),
      manualId: json['manualId'] as String? ?? '',
      parcelIds:
          (json['parcelIds'] as List?)?.map((e) => e as String).toList() ?? [],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type,
      'dimensions': dimensions.toJson(),
      'transformMatrix': transformMatrix,
      'manualId': manualId,
      'parcelIds': parcelIds,
    };
  }

  // Helper method to create a copy with updated properties (for the labeling phase)
  ScannedObject copyWith({
    String? type,
    String? manualId,
    List<String>? parcelIds,
  }) {
    return ScannedObject(
      id: id,
      type: type ?? this.type,
      dimensions: dimensions,
      transformMatrix: transformMatrix,
      manualId: manualId ?? this.manualId,
      parcelIds: parcelIds ?? this.parcelIds,
    );
  }
}
