import 'dart:typed_data';

class Draft {
  const Draft({
    this.id,
    required this.building,
    required this.room,
    required this.category,
    required this.description,
  });

  final int? id;
  final String building;
  final String room;
  final String category;
  final String description;

  factory Draft.fromMap(Map<Object?, Object?> row) => Draft(
    id: row['id'] as int,
    building: row['building'] as String,
    room: row['room'] as String,
    category: row['category'] as String,
    description: row['description'] as String,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'building': building,
    'room': room,
    'category': category,
    'description': description,
  };
}

class OfflineReport {
  const OfflineReport({
    required this.requestId,
    required this.locationId,
    required this.roomId,
    required this.categoryId,
    required this.locationName,
    required this.roomName,
    required this.categoryName,
    required this.description,
    required this.createdAt,
  });

  final String requestId;
  final String locationId;
  final String roomId;
  final String categoryId;
  final String locationName;
  final String roomName;
  final String categoryName;
  final String description;
  final String createdAt;

  factory OfflineReport.fromMap(Map<Object?, Object?> row) => OfflineReport(
    requestId: row['request_id'] as String,
    locationId: row['location_id'] as String,
    roomId: row['room_id'] as String,
    categoryId: row['category_id'] as String,
    locationName: row['location_name'] as String,
    roomName: row['room_name'] as String,
    categoryName: row['category_name'] as String,
    description: row['description'] as String,
    createdAt: row['created_at'] as String,
  );

  Map<String, Object?> toMap() => {
    'request_id': requestId,
    'location_id': locationId,
    'room_id': roomId,
    'category_id': categoryId,
    'location_name': locationName,
    'room_name': roomName,
    'category_name': categoryName,
    'description': description,
    'created_at': createdAt,
  };

  Map<String, dynamic> toReportMap() => {
    'id': requestId,
    'client_request_id': requestId,
    'report_code': 'Waiting to sync',
    'description': description,
    'status': 'pending',
    'created_at': createdAt,
    'is_offline_pending': true,
    'facility_locations': {'name': locationName},
    'facility_rooms': {'name': roomName},
    'facility_categories': {'name': categoryName},
  };
}

class DraftPhoto {
  const DraftPhoto({
    required this.id,
    required this.draftId,
    required this.photoBytes,
    required this.createdAt,
  });

  final String id;
  final int draftId;
  final Uint8List photoBytes;
  final String createdAt;

  factory DraftPhoto.fromMap(Map<Object?, Object?> row) => DraftPhoto(
    id: row['id'] as String,
    draftId: row['draft_id'] as int,
    photoBytes: row['photo_bytes'] as Uint8List,
    createdAt: row['created_at'] as String,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'draft_id': draftId,
    'photo_bytes': photoBytes,
    'created_at': createdAt,
  };
}

class PendingReportPhoto {
  const PendingReportPhoto({
    required this.id,
    required this.requestId,
    required this.photoBytes,
    required this.createdAt,
  });

  final String id;
  final String requestId;
  final Uint8List photoBytes;
  final String createdAt;

  factory PendingReportPhoto.fromMap(Map<Object?, Object?> row) => PendingReportPhoto(
    id: row['id'] as String,
    requestId: row['request_id'] as String,
    photoBytes: row['photo_bytes'] as Uint8List,
    createdAt: row['created_at'] as String,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'request_id': requestId,
    'photo_bytes': photoBytes,
    'created_at': createdAt,
  };
}


