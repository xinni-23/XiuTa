// ==========================================
// FACILITY LOCATION MODEL
// ==========================================
class FacilityLocationModel {
  final String id;
  final String name;
  final String code;
  final String? description;
  final bool isActive;

  FacilityLocationModel({
    required this.id,
    required this.name,
    required this.code,
    this.description,
    required this.isActive,
  });

  factory FacilityLocationModel.fromJson(
      Map<String, dynamic> data,
      ) =>
      FacilityLocationModel(
        id: data['id'],
        name: data['name'],
        code: data['code'],
        description: data['description'],
        isActive: data['is_active'] == true ||
            data['is_active'] == 1,
      );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'code': code,
    'description': description,
    'is_active': isActive ? 1 : 0,
  };
}


// ==========================================
// FACILITY ROOM MODEL
// ==========================================
class FacilityRoomModel {
  final String id;
  final String locationId;
  final String name;
  final String code;
  final bool isActive;

  FacilityRoomModel({
    required this.id,
    required this.locationId,
    required this.name,
    required this.code,
    required this.isActive,
  });

  factory FacilityRoomModel.fromJson(
      Map<String, dynamic> data,
      ) =>
      FacilityRoomModel(
        id: data['id'],
        locationId: data['location_id'],
        name: data['name'],
        code: data['code'],
        isActive: data['is_active'] == true ||
            data['is_active'] == 1,
      );

  Map<String, dynamic> toMap() => {
    'id': id,
    'location_id': locationId,
    'name': name,
    'code': code,
    'is_active': isActive ? 1 : 0,
  };
}


// ==========================================
// FACILITY CATEGORY MODEL
// ==========================================
class FacilityCategoryModel {
  final String id;
  final String name;
  final String? description;
  final bool isActive;

  FacilityCategoryModel({
    required this.id,
    required this.name,
    this.description,
    required this.isActive,
  });

  factory FacilityCategoryModel.fromJson(
      Map<String, dynamic> data,
      ) =>
      FacilityCategoryModel(
        id: data['id'],
        name: data['name'],
        description: data['description'],
        isActive: data['is_active'] == true ||
            data['is_active'] == 1,
      );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'description': description,
    'is_active': isActive ? 1 : 0,
  };
}


// ==========================================
// FACILITY ROOM CATEGORY MODEL
// ==========================================
class FacilityRoomCategoryModel {
  final String roomId;
  final String categoryId;

  FacilityRoomCategoryModel({
    required this.roomId,
    required this.categoryId,
  });

  factory FacilityRoomCategoryModel.fromJson(
      Map<String, dynamic> data,
      ) =>
      FacilityRoomCategoryModel(
        roomId: data['room_id'],
        categoryId: data['category_id'],
      );

  Map<String, dynamic> toMap() => {
    'room_id': roomId,
    'category_id': categoryId,
  };
}


// ==========================================
// FACILITY REPORT MODEL
// ==========================================
class ReportModel {
  final String id;
  final String clientRequestId;
  final String reportCode;
  final String reporterId;
  final String locationId;
  final String roomId;
  final String categoryId;
  final String description;
  final String? photoPath;
  final String status;
  final String? adminRemark;
  final String? rejectionReason;
  final String createdAt;
  final String updatedAt;
  final String? completedAt;

  ReportModel({
    required this.id,
    required this.clientRequestId,
    required this.reportCode,
    required this.reporterId,
    required this.locationId,
    required this.roomId,
    required this.categoryId,
    required this.description,
    this.photoPath,
    required this.status,
    this.adminRemark,
    this.rejectionReason,
    required this.createdAt,
    required this.updatedAt,
    this.completedAt,
  });

  factory ReportModel.fromJson(
      Map<String, dynamic> data,
      ) =>
      ReportModel(
        id: data['id'],
        clientRequestId: data['client_request_id'],
        reportCode: data['report_code'],
        reporterId: data['reporter_id'],
        locationId: data['location_id'],
        roomId: data['room_id'],
        categoryId: data['category_id'],
        description: data['description'],
        photoPath: data['photo_path'],
        status: data['status'],
        adminRemark: data['admin_remark'],
        rejectionReason: data['rejection_reason'],
        createdAt: data['created_at'],
        updatedAt: data['updated_at'],
        completedAt: data['completed_at'],
      );

  Map<String, dynamic> toMap() => {
    'id': id,
    'client_request_id': clientRequestId,
    'report_code': reportCode,
    'reporter_id': reporterId,
    'location_id': locationId,
    'room_id': roomId,
    'category_id': categoryId,
    'description': description,
    'photo_path': photoPath,
    'status': status,
    'admin_remark': adminRemark,
    'rejection_reason': rejectionReason,
    'created_at': createdAt,
    'updated_at': updatedAt,
    'completed_at': completedAt,
  };
}


// ==========================================
// REPORT STATUS HISTORY MODEL
// ==========================================
class ReportHistoryModel {
  final String id;
  final String reportId;
  final String changedBy;
  final String oldStatus;
  final String newStatus;
  final String? remark;
  final String createdAt;

  ReportHistoryModel({
    required this.id,
    required this.reportId,
    required this.changedBy,
    required this.oldStatus,
    required this.newStatus,
    this.remark,
    required this.createdAt,
  });

  factory ReportHistoryModel.fromJson(
      Map<String, dynamic> data,
      ) =>
      ReportHistoryModel(
        id: data['id'],
        reportId: data['report_id'],
        changedBy: data['changed_by'],
        oldStatus: data['old_status'],
        newStatus: data['new_status'],
        remark: data['remark'],
        createdAt: data['created_at'],
      );

  Map<String, dynamic> toMap() => {
    'id': id,
    'report_id': reportId,
    'changed_by': changedBy,
    'old_status': oldStatus,
    'new_status': newStatus,
    'remark': remark,
    'created_at': createdAt,
  };
}


// ==========================================
// NOTIFICATION MODEL
// ==========================================
class NotificationModel {
  final String id;
  final String userId;
  final String? reportId;
  final String? announcementId;
  final String title;
  final String body;
  final String type;
  final String? createdBy;
  final String? readAt;
  final String createdAt;

  NotificationModel({
    required this.id,
    required this.userId,
    this.reportId,
    this.announcementId,
    required this.title,
    required this.body,
    this.type = 'report_update',
    this.createdBy,
    this.readAt,
    required this.createdAt,
  });

  factory NotificationModel.fromJson(
      Map<String, dynamic> data,
      ) =>
      NotificationModel(
        id: data['id'],
        userId: data['user_id'],
        reportId: data['report_id'],
        announcementId: data['announcement_id'],
        title: data['title'],
        body: data['body'],
        type: data['type'] ?? 'report_update',
        createdBy: data['created_by'],
        readAt: data['read_at'],
        createdAt: data['created_at'],
      );

  Map<String, dynamic> toMap() => {
    'id': id,
    'user_id': userId,
    'report_id': reportId,
    'announcement_id': announcementId,
    'title': title,
    'body': body,
    'type': type,
    'created_by': createdBy,
    'read_at': readAt,
    'created_at': createdAt,
  };
  bool get isRead => readAt != null;
  bool get isAnnouncement => type == 'announcement';
  bool get isReportUpdate => type == 'report_update';
  bool get isNewReport => type == 'new_report';
}

// ==========================================
// ANNOUNCEMENT MODEL
// ==========================================
class AnnouncementModel {
  final String id;
  final String title;
  final String content;
  final String status;
  final String createdBy;
  final String createdAt;
  final String updatedAt;
  final String? publishedAt;

  AnnouncementModel({
    required this.id,
    required this.title,
    required this.content,
    required this.status,
    required this.createdBy,
    required this.createdAt,
    required this.updatedAt,
    this.publishedAt,
  });

  factory AnnouncementModel.fromJson(
      Map<String, dynamic> data,
      ) =>
      AnnouncementModel(
        id: data['id'],
        title: data['title'],
        content: data['content'],
        status: data['status'],
        createdBy: data['created_by'],
        createdAt: data['created_at'],
        updatedAt: data['updated_at'],
        publishedAt: data['published_at'],
      );

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'content': content,
    'status': status,
    'created_by': createdBy,
    'created_at': createdAt,
    'updated_at': updatedAt,
    'published_at': publishedAt,
  };
  bool get isPublished => status == 'published';
  bool get isDraft => status == 'draft';
}
