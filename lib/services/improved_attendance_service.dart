import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/event_model.dart';

class ImprovedAttendanceService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  /// Get user's attendance percentage based only on included events
  Future<double> getUserAttendancePercentage(String userId) async {
    try {
      // Get all events
      final eventsSnapshot = await _firestore
          .collection('events')
          .orderBy('createdAt', descending: true)
          .get();

      // Filter events where user is included
      final includedEvents = eventsSnapshot.docs.where((doc) {
        final eventData = doc.data();
        final event = EventModel.fromMap({...eventData, 'id': doc.id});

        return _isUserIncludedInEvent(userId, event);
      }).toList();

      if (includedEvents.isEmpty) {
        return 0.0;
      }

      // Get attendance records for included events
      final attendanceSnapshot = await _firestore
          .collection('attendance')
          .where('userId', isEqualTo: userId)
          .get();

      final attendedEvents = attendanceSnapshot.docs
          .where((attendanceDoc) {
            final attendanceData = attendanceDoc.data();
            final eventId = attendanceData['eventId'];

            return includedEvents.any((eventDoc) => eventDoc.id == eventId);
          })
          .where((attendanceDoc) {
            return attendanceDoc.data()['status'] == 'present';
          })
          .length;

      // Calculate percentage
      final percentage = (attendedEvents / includedEvents.length) * 100;
      return double.parse(percentage.toStringAsFixed(1));
    } catch (e) {
      print('Error calculating attendance percentage: $e');
      return 0.0;
    }
  }

  /// Check if user is included in an event
  bool _isUserIncludedInEvent(String userId, EventModel event) {
    if (event.includeAllMembers) {
      // If includeAllMembers is true, check if user is not in excluded list
      if (event.excludedMembers == null || event.excludedMembers!.isEmpty) {
        return true;
      }
      return !event.excludedMembers!.contains(userId);
    } else {
      // If includeAllMembers is false, check if user is in included list
      return event.includedMembers.contains(userId);
    }
  }

  /// Get events where user is included
  Future<List<EventModel>> getUserIncludedEvents(String userId) async {
    try {
      final eventsSnapshot = await _firestore
          .collection('events')
          .orderBy('createdAt', descending: true)
          .get();

      final includedEvents = eventsSnapshot.docs
          .map((doc) {
            final eventData = doc.data();
            return EventModel.fromMap({...eventData, 'id': doc.id});
          })
          .where((event) => _isUserIncludedInEvent(userId, event))
          .toList();

      return includedEvents;
    } catch (e) {
      print('Error getting user included events: $e');
      return [];
    }
  }

  /// Get user's attendance statistics
  Future<Map<String, dynamic>> getUserAttendanceStats(String userId) async {
    try {
      final includedEvents = await getUserIncludedEvents(userId);

      if (includedEvents.isEmpty) {
        return {
          'totalEvents': 0,
          'attendedEvents': 0,
          'attendancePercentage': 0.0,
        };
      }

      // Get attendance records
      final attendanceSnapshot = await _firestore
          .collection('attendance')
          .where('userId', isEqualTo: userId)
          .get();

      final attendedEvents = attendanceSnapshot.docs.where((attendanceDoc) {
        final attendanceData = attendanceDoc.data();
        final eventId = attendanceData['eventId'];

        return includedEvents.any((event) => event.id == eventId) &&
            attendanceData['status'] == 'present';
      }).length;

      final percentage = (attendedEvents / includedEvents.length) * 100;

      return {
        'totalEvents': includedEvents.length,
        'attendedEvents': attendedEvents,
        'attendancePercentage': double.parse(percentage.toStringAsFixed(1)),
      };
    } catch (e) {
      print('Error getting user attendance stats: $e');
      return {
        'totalEvents': 0,
        'attendedEvents': 0,
        'attendancePercentage': 0.0,
      };
    }
  }

  /// Mark attendance for users included in event
  Future<void> markAttendanceForEvent({
    required String eventId,
    required List<String> userIds,
    required Map<String, String> attendanceStatus,
    required String eventTitle,
  }) async {
    try {
      final managerId = _auth.currentUser?.uid;
      final managerDoc = await _firestore
          .collection('users')
          .doc(managerId)
          .get();
      final managerName =
          managerDoc.data()?['name'] ??
          managerDoc.data()?['email'] ??
          'Unknown';

      final eventRef = _firestore.collection('events').doc(eventId);

      await _firestore.runTransaction((transaction) async {
        // READ PHASE: Get all documents first
        final eventSnap = await transaction.get(eventRef);
        if (!eventSnap.exists) {
          throw Exception('Event not found');
        }

        int presentCount = (eventSnap.data()?['presentCount'] ?? 0) as int;
        int absentCount = (eventSnap.data()?['absentCount'] ?? 0) as int;

        // Get all user documents and existing attendance documents
        final Map<String, DocumentSnapshot> userDocs = {};
        final Map<String, DocumentSnapshot> attendanceDocs = {};

        for (final userId in userIds) {
          final attendanceDocId = '${eventId}_$userId';
          final attendanceRef = _firestore
              .collection('attendance')
              .doc(attendanceDocId);
          attendanceDocs[userId] = await transaction.get(attendanceRef);

          final userRef = _firestore.collection('users').doc(userId);
          userDocs[userId] = await transaction.get(userRef);
        }

        // WRITE PHASE: Now do all writes
        for (final userId in userIds) {
          final attendanceDocId = '${eventId}_$userId';
          final attendanceRef = _firestore
              .collection('attendance')
              .doc(attendanceDocId);

          final attendanceSnap = attendanceDocs[userId];
          final previousStatus = attendanceSnap != null && attendanceSnap.exists
              ? (attendanceSnap.data() as Map<String, dynamic>)['status']
              : null;

          // Only update if status changed
          if (previousStatus != attendanceStatus[userId]) {
            // Update counters
            if (previousStatus == 'present') presentCount--;
            if (previousStatus == 'absent') absentCount--;

            if (attendanceStatus[userId] == 'present') presentCount++;
            if (attendanceStatus[userId] == 'absent') absentCount++;

            // Get user name from pre-fetched document
            final userSnap = userDocs[userId];
            final userName = userSnap != null
                ? (userSnap.data() as Map<String, dynamic>)['name'] ??
                      (userSnap.data() as Map<String, dynamic>)['email'] ??
                      'Unknown'
                : 'Unknown';

            // Set attendance document
            transaction.set(attendanceRef, {
              'eventId': eventId,
              'eventName': eventTitle,
              'userId': userId,
              'name': userName,
              'status': attendanceStatus[userId] ?? 'absent',
              'markedById': managerId,
              'markedByName': managerName,
              'timestamp': FieldValue.serverTimestamp(),
            });
          }
        }

        // Prevent negative counts
        if (presentCount < 0) presentCount = 0;
        if (absentCount < 0) absentCount = 0;

        // Update event counters
        transaction.update(eventRef, {
          'presentCount': presentCount,
          'absentCount': absentCount,
        });
      });
    } catch (e) {
      print('Error marking attendance: $e');
      rethrow;
    }
  }

  /// Get users included in an event for attendance marking
  Future<List<Map<String, dynamic>>> getUsersForEventAttendance(
    String eventId,
  ) async {
    try {
      final eventDoc = await _firestore.collection('events').doc(eventId).get();
      if (!eventDoc.exists) {
        return [];
      }

      final eventData = eventDoc.data()!;
      final event = EventModel.fromMap({...eventData, 'id': eventId});

      // Get all users
      final usersSnapshot = await _firestore.collection('users').get();
      final allUsers = usersSnapshot.docs
          .map(
            (doc) => {
              'uid': doc.id,
              'name': doc.data()['name'] ?? doc.data()['email'] ?? 'Unknown',
              'email': doc.data()['email'] ?? '',
              'role': doc.data()['role'] ?? 'member',
            },
          )
          .toList();

      // Filter users based on event inclusion rules
      final includedUsers = allUsers.where((user) {
        return _isUserIncludedInEvent(user['uid'], event);
      }).toList();

      return includedUsers;
    } catch (e) {
      print('Error getting users for event attendance: $e');
      return [];
    }
  }
}
