class XZPoint {
  const XZPoint({required this.x, required this.z});

  final double x;
  final double z;

  factory XZPoint.fromJson(Map<String, dynamic> json) => XZPoint(
        x: (json['x'] as num).toDouble(),
        z: (json['z'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {'x': x, 'z': z};
}

class WallSegment {
  const WallSegment({
    required this.id,
    required this.start,
    required this.end,
    this.height,
  });

  final String id;
  final XZPoint start;
  final XZPoint end;
  final double? height;

  factory WallSegment.fromJson(Map<String, dynamic> json) => WallSegment(
        id: json['id']?.toString() ?? '',
        start: XZPoint.fromJson(Map<String, dynamic>.from(json['start'])),
        end: XZPoint.fromJson(Map<String, dynamic>.from(json['end'])),
        height: (json['height'] as num?)?.toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'start': start.toJson(),
        'end': end.toJson(),
        if (height != null) 'height': height,
      };
}

class FloorPolygon {
  const FloorPolygon({required this.points});

  final List<XZPoint> points;

  factory FloorPolygon.fromJson(Map<String, dynamic> json) {
    final pts = (json['points'] as List? ?? const [])
        .map((p) => XZPoint.fromJson(Map<String, dynamic>.from(p)))
        .toList();
    return FloorPolygon(points: pts);
  }

  Map<String, dynamic> toJson() => {
        'points': points.map((p) => p.toJson()).toList(),
      };
}

class RoomShell {
  const RoomShell({this.walls = const [], this.floors = const []});

  final List<WallSegment> walls;
  final List<FloorPolygon> floors;

  RoomShell copyWith({
    List<WallSegment>? walls,
    List<FloorPolygon>? floors,
  }) =>
      RoomShell(
        walls: walls ?? this.walls,
        floors: floors ?? this.floors,
      );

  static const empty = RoomShell();
}
