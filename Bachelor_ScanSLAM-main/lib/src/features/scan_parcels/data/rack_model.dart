import 'package:flutter/foundation.dart';

class RackMeta {
  final String rackId;
  final int shelves;
  final bool topToBottom;
  final String? prefix;

  RackMeta({
    required this.rackId,
    required this.shelves,
    required this.topToBottom,
    this.prefix,
  });

  factory RackMeta.fromMap(Map<String, dynamic> map) {
    int parseShelves(dynamic v) {
      if (v == null) return 0;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString()) ?? 0;
    }

    bool parseBool(dynamic v) {
      if (v is bool) return v;
      final s = v?.toString().toLowerCase();
      return s == 'true' || s == '1' || s == 'yes';
    }

    return RackMeta(
      rackId: (map['rackId'] ?? '').toString(),
      shelves: parseShelves(map['shelves']),
      topToBottom: parseBool(map['topToBottom']),
      prefix: (map['prefix'] == null || map['prefix'].toString().isEmpty)
          ? null
          : map['prefix'].toString(),
    );
  }

  Map<String, dynamic> toMap() => {
    'rackId': rackId,
    'shelves': shelves,
    'topToBottom': topToBottom,
    if (prefix != null && prefix!.isNotEmpty) 'prefix': prefix,
  };

  String shelfLabel(int zeroBasedIdx) => '${prefix ?? ''}${zeroBasedIdx + 1}';

  RackMeta copyWith({
    String? rackId,
    int? shelves,
    bool? topToBottom,
    String? prefix,
  }) => RackMeta(
    rackId: rackId ?? this.rackId,
    shelves: shelves ?? this.shelves,
    topToBottom: topToBottom ?? this.topToBottom,
    prefix: prefix ?? this.prefix,
  );

  @override
  String toString() =>
      'RackMeta(rackId:$rackId, shelves:$shelves, topToBottom:$topToBottom, prefix:$prefix)';
}
