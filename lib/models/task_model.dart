import 'package:cloud_firestore/cloud_firestore.dart';

enum TaskStatus {
  notCompleted('not_completed'),
  ongoing('ongoing'),
  completed('completed');

  const TaskStatus(this.value);
  final String value;

  static TaskStatus fromString(String value) {
    switch (value) {
      case 'not_completed':
        return TaskStatus.notCompleted;
      case 'ongoing':
        return TaskStatus.ongoing;
      case 'completed':
        return TaskStatus.completed;
      default:
        return TaskStatus.notCompleted;
    }
  }
}

class TaskModel {
  final String id;
  final String title;
  final String description;
  final String assignedUserId;
  final String createdBy;
  final TaskStatus status;
  final String progressMessage;
  final DateTime? dueDate;
  final DateTime createdAt;
  final DateTime updatedAt;

  TaskModel({
    required this.id,
    required this.title,
    required this.description,
    required this.assignedUserId,
    required this.createdBy,
    required this.status,
    this.progressMessage = '',
    this.dueDate,
    required this.createdAt,
    required this.updatedAt,
  });

  // ─── Safely parse a date that could be a Firestore Timestamp OR ISO String ──
  // task_service.dart saves as toIso8601String(), but older docs or server
  // writes may store as Timestamp. This handles both without crashing.
  static DateTime _parseDate(dynamic value) {
    if (value == null) return DateTime.now();
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value) ?? DateTime.now();
    return DateTime.now();
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'assignedUserId': assignedUserId,
      'createdBy': createdBy,
      'status': status.value,
      'progressMessage': progressMessage,
      'dueDate': dueDate?.toIso8601String(),
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory TaskModel.fromMap(Map<String, dynamic> map) {
    return TaskModel(
      id: map['id'] ?? '',
      title: map['title'] ?? '',
      description: map['description'] ?? '',
      assignedUserId: map['assignedUserId'] ?? '',
      createdBy: map['createdBy'] ?? '',
      status: TaskStatus.fromString(map['status'] ?? 'not_completed'),
      progressMessage: map['progressMessage'] ?? '',
      dueDate: map['dueDate'] != null
          ? DateTime.tryParse(map['dueDate'].toString())
          : null,
      // FIX: Was `(map['createdAt'] as Timestamp).toDate()` which crashes when
      // the value is an ISO String (as saved by task_service.dart).
      // _parseDate() now handles both Timestamp and String gracefully.
      createdAt: _parseDate(map['createdAt']),
      updatedAt: _parseDate(map['updatedAt']),
    );
  }

  TaskModel copyWith({
    String? id,
    String? title,
    String? description,
    String? assignedUserId,
    String? createdBy,
    TaskStatus? status,
    String? progressMessage,
    DateTime? dueDate,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return TaskModel(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      assignedUserId: assignedUserId ?? this.assignedUserId,
      createdBy: createdBy ?? this.createdBy,
      status: status ?? this.status,
      progressMessage: progressMessage ?? this.progressMessage,
      dueDate: dueDate ?? this.dueDate,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
