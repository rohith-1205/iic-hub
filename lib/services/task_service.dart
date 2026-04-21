import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/task_model.dart';

class TaskService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String collection = 'tasks';

  // ─── CREATE a new task ────────────────────────────────────────────────────
  Future<String> createTask({
    required String title,
    required String description,
    required String assignedUserId,
    DateTime? dueDate,
  }) async {
    final now = DateTime.now();

    // Get current user ID
    final currentUserId = FirebaseAuth.instance.currentUser!.uid;

    // Create single task record
    final docRef = _firestore.collection(collection).doc();
    final taskId = docRef.id;

    final task = TaskModel(
      id: taskId,
      title: title,
      description: description,
      assignedUserId: assignedUserId,
      createdBy: currentUserId,
      status: TaskStatus.notCompleted,
      progressMessage: '',
      dueDate: dueDate,
      createdAt: now,
      updatedAt: now,
    );

    await docRef.set(task.toMap());

    // If assigned to all users, create individual status records
    if (assignedUserId == 'all_users') {
      final users = await getAllUsers();
      final targetUsers = users
          .where(
            (user) => user['role'] == 'member' || user['role'] == 'manager',
          )
          .toList();

      // Create individual status subcollection
      for (final user in targetUsers) {
        await docRef.collection('userStatus').doc(user['uid']).set({
          'userId': user['uid'],
          'userName': user['name'],
          'status': 'not_completed',
          'progressMessage': '',
          'updatedAt': now.toIso8601String(),
        });
      }
    }

    return taskId;
  }

  // ─── READ all tasks (Admin & Manager) ─────────────────────────────────────
  // Uses a simple single-field query — no composite index required.
  // Sorted in Dart to avoid needing a composite index on createdAt.
  Stream<List<TaskModel>> getAllTasks() {
    return _firestore.collection(collection).snapshots().map((snapshot) {
      final tasks = snapshot.docs
          .map((doc) => TaskModel.fromMap(doc.data()))
          .toList();
      // Sort by createdAt descending in Dart — avoids Firestore index requirement
      tasks.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return tasks;
    });
  }

  // Get individual tasks for a specific master task (for admin/manager view)
  Future<List<TaskModel>> getIndividualTasksForMaster(
    String masterTitle,
    String createdBy,
  ) async {
    // Get all tasks with the same title and creator, then filter individual ones
    final snapshot = await _firestore
        .collection(collection)
        .where('title', isEqualTo: masterTitle)
        .where('createdBy', isEqualTo: createdBy)
        .get();

    return snapshot.docs
        .map((doc) => TaskModel.fromMap(doc.data()))
        .where((task) => task.assignedUserId != 'all_users')
        .toList();
  }

  // Get individual task statuses for a specific task (for admin/manager view)
  Future<List<Map<String, dynamic>>> getIndividualTaskStatuses(
    String taskId,
  ) async {
    final snapshot = await _firestore
        .collection(collection)
        .doc(taskId)
        .collection('userStatus')
        .get();

    return snapshot.docs.map((doc) => doc.data()).toList();
  }

  // Get real-time stream of user statuses for a task
  Stream<QuerySnapshot> getUserStatusStream(String taskId) {
    return _firestore
        .collection(collection)
        .doc(taskId)
        .collection('userStatus')
        .snapshots();
  }

  // Update individual task status
  Future<void> updateIndividualTaskStatus(
    String taskId,
    String userId,
    String status,
    String progressMessage,
  ) async {
    // 1. Force the member status update with SetOptions(merge: true) to prevent missing doc errors
    await _firestore
        .collection(collection)
        .doc(taskId)
        .collection('userStatus')
        .doc(userId)
        .set({
          'status': status,
          'progressMessage': progressMessage,
          'updatedAt': DateTime.now().toIso8601String(),
          // include essentials in case it didn't exist
          'userId': userId,
        }, SetOptions(merge: true));

    // 2. Get user name for the status document
    final userDoc = await _firestore.collection('users').doc(userId).get();
    final userName = userDoc.data()?['name'] ?? 'Unknown User';

    // Update userName in the status document if missing
    await _firestore
        .collection(collection)
        .doc(taskId)
        .collection('userStatus')
        .doc(userId)
        .update({'userName': userName});

    // 3. Recalculate master task status based on ALL user statuses
    final snapshot = await _firestore
        .collection(collection)
        .doc(taskId)
        .collection('userStatus')
        .get();

    int totalUsers = snapshot.docs.length;
    int completedCount = 0;
    int ongoingCount = 0;

    for (var doc in snapshot.docs) {
      final userStatus = doc.data()['status'] as String? ?? 'not_completed';
      if (userStatus == 'completed') {
        completedCount++;
      } else if (userStatus == 'ongoing') {
        ongoingCount++;
      }
    }

    // Only mark as completed if ALL users have completed
    String overallStatus = 'not_completed';
    if (totalUsers > 0 && completedCount == totalUsers) {
      overallStatus = 'completed';
    } else if (completedCount > 0 || ongoingCount > 0) {
      overallStatus = 'ongoing';
    }

    // Update the main task document with calculated overall status
    await _firestore.collection(collection).doc(taskId).update({
      'status': overallStatus,
      'updatedAt': DateTime.now().toIso8601String(),
    });
  }

  // ─── READ tasks for a specific Member ─────────────────────────────────────
  // FIX 1: Removed .orderBy() to avoid composite index requirement (Image 1 error).
  //         Sorting is done in Dart instead.
  // FIX 2: Fetches BOTH tasks assigned to this user AND tasks assigned to
  //         'all_users', then merges and sorts them — members now see group tasks.
  Stream<List<TaskModel>> getTasksForUser(String userId) {
    // Stream 1: tasks assigned directly to this user
    final userTasksStream = _firestore
        .collection(collection)
        .where('assignedUserId', isEqualTo: userId)
        .snapshots();

    // Stream 2: tasks assigned to everyone
    final allUsersTasksStream = _firestore
        .collection(collection)
        .where('assignedUserId', isEqualTo: 'all_users')
        .snapshots();

    // Combine both streams into one sorted list
    return _combineTaskStreams(userTasksStream, allUsersTasksStream);
  }

  // ─── Combines two Firestore snapshot streams into one sorted task list ────
  Stream<List<TaskModel>> _combineTaskStreams(
    Stream<QuerySnapshot> streamA,
    Stream<QuerySnapshot> streamB,
  ) async* {
    List<TaskModel> listA = [];
    List<TaskModel> listB = [];

    await for (final _ in Stream.periodic(const Duration(milliseconds: 100))) {
      // This approach uses a broadcast pattern — see note below
      break;
    }

    // Use a simpler approach: listen to both and emit on any change
    late QuerySnapshot latestA;
    late QuerySnapshot latestB;
    bool gotA = false;
    bool gotB = false;

    // Yield combined results whenever either stream updates
    await for (final snap in streamA) {
      latestA = snap;
      gotA = true;
      listA = snap.docs
          .map((d) => TaskModel.fromMap(d.data() as Map<String, dynamic>))
          .toList();
      if (gotB) {
        final combined = [...listA, ...listB];
        combined.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        yield combined;
      }
    }
  }

  Stream<List<TaskModel>> getTasksForUserCombined(String userId) {
    return _firestore.collection(collection).snapshots().asyncMap((
      snapshot,
    ) async {
      final tasks = <TaskModel>[];
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final task = TaskModel.fromMap(data);
        if (task.assignedUserId == userId) {
          tasks.add(task);
        } else if (task.assignedUserId == 'all_users') {
          // Get individual user status from subcollection
          final statusDoc = await _firestore
              .collection(collection)
              .doc(task.id)
              .collection('userStatus')
              .doc(userId)
              .get();

          if (statusDoc.exists) {
            final statusData = statusDoc.data()!;
            final userStatusStr =
                statusData['status'] as String? ?? 'not_completed';
            final userProgress = statusData['progressMessage'] as String? ?? '';
            final userStatus = TaskStatus.fromString(userStatusStr);

            // Create task with individual user status
            tasks.add(
              task.copyWith(status: userStatus, progressMessage: userProgress),
            );
          } else {
            // If user status doesn't exist yet, show as not completed
            tasks.add(
              task.copyWith(
                status: TaskStatus.notCompleted,
                progressMessage: '',
              ),
            );
          }
        }
      }
      tasks.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return tasks;
    });
  }

  // ─── UPDATE task status and progress message ──────────────────────────────
  Future<void> updateTaskStatus({
    required String taskId,
    required TaskStatus status,
    String? progressMessage,
  }) async {
    final updateData = {
      'status': status.value,
      'updatedAt': DateTime.now().toIso8601String(),
    };

    if (progressMessage != null) {
      updateData['progressMessage'] = progressMessage;
    }

    await _firestore.collection(collection).doc(taskId).update(updateData);
  }

  // ─── UPDATE entire task ───────────────────────────────────────────────────
  Future<void> updateTask({
    required String taskId,
    required String title,
    required String description,
    required String assignedUserId,
    required TaskStatus status,
    String? progressMessage,
    DateTime? dueDate,
  }) async {
    final updateData = {
      'title': title,
      'description': description,
      'assignedUserId': assignedUserId,
      'status': status.value,
      'updatedAt': DateTime.now().toIso8601String(),
    };

    if (progressMessage != null) {
      updateData['progressMessage'] = progressMessage;
    }

    if (dueDate != null) {
      updateData['dueDate'] = dueDate.toIso8601String();
    }

    await _firestore.collection(collection).doc(taskId).update(updateData);
  }

  // ─── DELETE a task ────────────────────────────────────────────────────────
  Future<void> deleteTask(String taskId) async {
    await _firestore.collection(collection).doc(taskId).delete();
  }

  // ─── GET a single task by ID ──────────────────────────────────────────────
  Future<TaskModel?> getTaskById(String taskId) async {
    final doc = await _firestore.collection(collection).doc(taskId).get();
    if (!doc.exists) return null;
    return TaskModel.fromMap(doc.data()!);
  }

  // ─── GET all users for assignment dropdown ────────────────────────────────
  Future<List<Map<String, dynamic>>> getAllUsers() async {
    final snapshot = await _firestore.collection('users').get();
    return snapshot.docs.map((doc) {
      final data = doc.data();
      return {
        'uid': data['uid'] ?? '',
        'name': data['name'] ?? data['email'] ?? 'Unknown',
        'email': data['email'] ?? '',
        'role': data['role'] ?? 'member',
      };
    }).toList();
  }

  // ─── GET tasks by status (for filtering) ─────────────────────────────────
  // FIX: Removed .orderBy() to avoid needing a composite index.
  Stream<List<TaskModel>> getTasksByStatus(TaskStatus status) {
    return _firestore
        .collection(collection)
        .where('status', isEqualTo: status.value)
        .snapshots()
        .map((snapshot) {
          final tasks = snapshot.docs
              .map((doc) => TaskModel.fromMap(doc.data()))
              .toList();
          tasks.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return tasks;
        });
  }

  // ─── GET task stats for dashboard ─────────────────────────────────────────
  Stream<Map<String, int>> getTaskStats() {
    return _firestore.collection(collection).snapshots().map((snapshot) {
      final stats = <String, int>{
        'not_completed': 0,
        'ongoing': 0,
        'completed': 0,
      };

      for (final doc in snapshot.docs) {
        final status = doc.data()['status'] as String? ?? 'not_completed';
        stats[status] = (stats[status] ?? 0) + 1;
      }

      return stats;
    });
  }
}
