import 'package:cloud_firestore/cloud_firestore.dart';

class EventModel {
  final String id;
  final String title;
  final String description;
  final String reference;
  final DateTime eventDate;
  final String eventTime;
  final String createdBy;
  final DateTime createdAt;
  final int presentCount;
  final int absentCount;
  final List<String> includedMembers;
  final List<String>? excludedMembers;
  final bool includeAllMembers;

  EventModel({
    required this.id,
    required this.title,
    required this.description,
    required this.reference,
    required this.eventDate,
    required this.eventTime,
    required this.createdBy,
    required this.createdAt,
    required this.presentCount,
    required this.absentCount,
    required this.includedMembers,
    this.excludedMembers,
    this.includeAllMembers = true,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'reference': reference,
      'eventDate': Timestamp.fromDate(eventDate),
      'eventTime': eventTime,
      'createdBy': createdBy,
      'createdAt': Timestamp.fromDate(createdAt),
      'presentCount': presentCount,
      'absentCount': absentCount,
      'includedMembers': includedMembers,
      'excludedMembers': excludedMembers,
      'includeAllMembers': includeAllMembers,
    };
  }

  factory EventModel.fromMap(Map<String, dynamic> map) {
    return EventModel(
      id: map['id'] ?? '',
      title: map['title'] ?? '',
      description: map['description'] ?? '',
      reference: map['reference'] ?? '',
      eventDate: (map['eventDate'] as Timestamp).toDate(),
      eventTime: map['eventTime'] ?? '',
      createdBy: map['createdBy'] ?? '',
      createdAt: (map['createdAt'] as Timestamp).toDate(),
      presentCount: map['presentCount'] ?? 0,
      absentCount: map['absentCount'] ?? 0,
      includedMembers: List<String>.from(map['includedMembers'] ?? []),
      excludedMembers: map['excludedMembers'] != null
          ? List<String>.from(map['excludedMembers'])
          : null,
      includeAllMembers: map['includeAllMembers'] ?? true,
    );
  }

  EventModel copyWith({
    String? id,
    String? title,
    String? description,
    String? reference,
    DateTime? eventDate,
    String? eventTime,
    String? createdBy,
    DateTime? createdAt,
    int? presentCount,
    int? absentCount,
    List<String>? includedMembers,
    List<String>? excludedMembers,
    bool? includeAllMembers,
  }) {
    return EventModel(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      reference: reference ?? this.reference,
      eventDate: eventDate ?? this.eventDate,
      eventTime: eventTime ?? this.eventTime,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      presentCount: presentCount ?? this.presentCount,
      absentCount: absentCount ?? this.absentCount,
      includedMembers: includedMembers ?? this.includedMembers,
      excludedMembers: excludedMembers ?? this.excludedMembers,
      includeAllMembers: includeAllMembers ?? this.includeAllMembers,
    );
  }
}
