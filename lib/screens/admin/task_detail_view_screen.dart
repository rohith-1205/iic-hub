import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../models/task_model.dart';
import '../../services/task_service.dart';

class TaskDetailViewScreen extends StatefulWidget {
  final TaskModel task;

  const TaskDetailViewScreen({super.key, required this.task});

  @override
  State<TaskDetailViewScreen> createState() => _TaskDetailViewScreenState();
}

class _TaskDetailViewScreenState extends State<TaskDetailViewScreen> {
  final TaskService _taskService = TaskService();
  List<Map<String, dynamic>> _individualTasks = [];
  bool _isLoading = true;
  Map<String, dynamic>? _taskCreator;
  StreamSubscription<QuerySnapshot>? _userStatusStreamSubscription;

  @override
  void initState() {
    super.initState();
    _loadIndividualTasks();
    _loadTaskCreator();
  }

  @override
  void dispose() {
    _userStatusStreamSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadIndividualTasks() async {
    if (widget.task.assignedUserId != 'all_users') {
      setState(() {
        _isLoading = false;
        _individualTasks = [
          {
            'userId': widget.task.assignedUserId,
            'userName': _getUserName(widget.task.assignedUserId),
            'status': widget.task.status.value,
            'progressMessage': widget.task.progressMessage,
          },
        ];
      });
      return;
    }

    try {
      // Set up real-time listener for user status changes
      _userStatusStreamSubscription = _taskService
          .getUserStatusStream(widget.task.id)
          .listen((snapshot) {
            if (mounted) {
              final individualStatuses = snapshot.docs
                  .map((doc) => doc.data() as Map<String, dynamic>)
                  .toList();

              // Ensure proper data structure
              final processedStatuses = individualStatuses
                  .map(
                    (status) => {
                      'userId': status['userId'] ?? '',
                      'userName': status['userName'] ?? 'Unknown User',
                      'status': status['status'] ?? 'not_completed',
                      'progressMessage': status['progressMessage'] ?? '',
                    },
                  )
                  .toList();

              setState(() {
                _individualTasks = processedStatuses;
                _isLoading = false;
              });
            }
          });
    } catch (e) {
      print('Error loading individual tasks: $e');
      setState(() {
        _isLoading = false;
        _individualTasks = [];
      });
    }
  }

  Future<void> _loadTaskCreator() async {
    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.task.createdBy)
          .get();

      setState(() {
        _taskCreator = userDoc.data();
      });
    } catch (e) {
      // Handle error silently
    }
  }

  Color _getStatusColor(TaskStatus status) {
    switch (status) {
      case TaskStatus.notCompleted:
        return Colors.red;
      case TaskStatus.ongoing:
        return Colors.orange;
      case TaskStatus.completed:
        return Colors.green;
    }
  }

  String _getUserName(String userId) {
    // Check if it's the task creator
    if (_taskCreator != null && userId == widget.task.createdBy) {
      return _taskCreator!['name'] ?? 'Unknown User';
    }

    // Check if it's in the individual tasks list
    final individualTask = _individualTasks.firstWhere(
      (task) => task['userId'] == userId,
      orElse: () => {'userName': null},
    );

    if (individualTask['userName'] != null) {
      return individualTask['userName'];
    }

    // Fallback to fetching from Firestore
    _fetchUserNameFromFirestore(userId);
    return 'Loading...';
  }

  Future<void> _fetchUserNameFromFirestore(String userId) async {
    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .get();

      if (userDoc.exists && mounted) {
        final userName = userDoc.data()?['name'] ?? 'Unknown User';
        // Update the individual tasks list with the fetched name
        setState(() {
          final taskIndex = _individualTasks.indexWhere(
            (task) => task['userId'] == userId,
          );
          if (taskIndex != -1) {
            _individualTasks[taskIndex]['userName'] = userName;
          }
        });
      }
    } catch (e) {
      print('Error fetching user name: $e');
    }
  }

  int _getCompletedCount() {
    return _individualTasks
        .where((task) => task['status'] == 'completed')
        .length;
  }

  int _getOngoingCount() {
    return _individualTasks.where((task) => task['status'] == 'ongoing').length;
  }

  int _getNotCompletedCount() {
    return _individualTasks
        .where((task) => task['status'] == 'not_completed')
        .length;
  }

  // Calculate overall task status
  String _getOverallTaskStatus() {
    if (widget.task.assignedUserId != 'all_users') {
      return widget.task.status.value;
    }

    if (_individualTasks.isEmpty) {
      return 'not_completed';
    }

    final completedCount = _getCompletedCount();
    final totalCount = _individualTasks.length;

    if (completedCount == totalCount) {
      return 'completed';
    } else if (completedCount > 0) {
      return 'ongoing';
    } else {
      return 'not_completed';
    }
  }

  Color _getOverallTaskStatusColor() {
    final status = _getOverallTaskStatus();
    switch (status) {
      case 'completed':
        return Colors.green;
      case 'ongoing':
        return Colors.orange;
      default:
        return Colors.red;
    }
  }

  // Build vertical user status section
  Widget _buildUserStatusSection(
    String title,
    Color color,
    List<Map<String, dynamic>> tasks,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$title (${tasks.length})',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
              const SizedBox(height: 12),
              if (tasks.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'No users in this category',
                    style: TextStyle(color: Colors.grey[600], fontSize: 14),
                  ),
                )
              else
                Column(
                  children: tasks.map((task) {
                    final userName = task['userName'] ?? 'Unknown User';
                    final hasDescription =
                        task['status'] == 'completed' &&
                        (task['progressMessage'] ?? '').isNotEmpty;

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: GestureDetector(
                        onTap: () {
                          if (hasDescription) {
                            _showUserDescription(task);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: color.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: color.withOpacity(0.3)),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                task['status'] == 'completed'
                                    ? Icons.check_circle
                                    : task['status'] == 'ongoing'
                                    ? Icons.pending
                                    : Icons.radio_button_unchecked,
                                size: 20,
                                color: color,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      userName,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    if (task['progressMessage'] != null &&
                                        task['progressMessage']
                                            .toString()
                                            .isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        task['progressMessage'],
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey[600],
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              if (hasDescription)
                                Icon(
                                  Icons.info_outline,
                                  size: 16,
                                  color: color,
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // Build vertical progress item
  Widget _buildProgressItem(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Center(
              child: Text(
                '$count',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            label,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // Show user description dialog
  void _showUserDescription(Map<String, dynamic> task) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(task['userName'] ?? 'Unknown User'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Progress Description:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(task['progressMessage'] ?? 'No description provided'),
            if (widget.task.dueDate != null) ...[
              const SizedBox(height: 16),
              const Text(
                'Due Date:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                '${widget.task.dueDate!.day}/${widget.task.dueDate!.month}/${widget.task.dueDate!.year}',
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFE6C9),
        elevation: 0,
        title: const Text(
          'Task Details',
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1F2A60), Color(0xFF3A4BAF)],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Task Header Card
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      widget.task.title,
                                      style: const TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _getOverallTaskStatusColor()
                                          .withOpacity(0.2),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      _getOverallTaskStatus()
                                          .replaceAll('_', ' ')
                                          .toUpperCase(),
                                      style: TextStyle(
                                        color: _getOverallTaskStatusColor(),
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                widget.task.description,
                                style: const TextStyle(
                                  fontSize: 16,
                                  color: Colors.grey,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Icon(
                                    Icons.person,
                                    size: 16,
                                    color: Colors.grey[600],
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Created by: ${_getUserName(widget.task.createdBy)}',
                                    style: TextStyle(color: Colors.grey[600]),
                                  ),
                                ],
                              ),
                              if (widget.task.dueDate != null) ...[
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.schedule,
                                      size: 16,
                                      color: Colors.grey[600],
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Due: ${widget.task.dueDate!.day}/${widget.task.dueDate!.month}/${widget.task.dueDate!.year}',
                                      style: TextStyle(color: Colors.grey[600]),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Icon(
                                    Icons.group,
                                    size: 16,
                                    color: Colors.grey[600],
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    widget.task.assignedUserId == 'all_users'
                                        ? 'Assigned to: All Users'
                                        : 'Assigned to: ${_getUserName(widget.task.assignedUserId)}',
                                    style: TextStyle(color: Colors.grey[600]),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 20),

                      // Statistics Card (only for "All Users" tasks)
                      if (widget.task.assignedUserId == 'all_users') ...[
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Progress Overview',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Column(
                                  children: [
                                    _buildProgressItem(
                                      'Completed',
                                      _getCompletedCount(),
                                      Colors.green,
                                    ),
                                    const SizedBox(height: 12),
                                    _buildProgressItem(
                                      'Ongoing',
                                      _getOngoingCount(),
                                      Colors.orange,
                                    ),
                                    const SizedBox(height: 12),
                                    _buildProgressItem(
                                      'Not Started',
                                      _getNotCompletedCount(),
                                      Colors.red,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                      ],

                      // Individual Statuses - Horizontal Layout
                      const Text(
                        'Individual Statuses',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 12),

                      _isLoading
                          ? const Center(
                              child: CircularProgressIndicator(
                                color: Colors.white,
                              ),
                            )
                          : _individualTasks.isEmpty
                          ? const Center(
                              child: Text(
                                'No individual tasks found',
                                style: TextStyle(color: Colors.white),
                              ),
                            )
                          : Column(
                              children: [
                                // Completed Users - Horizontal Scroll
                                if (_getCompletedCount() > 0) ...[
                                  _buildUserStatusSection(
                                    'Completed',
                                    Colors.green,
                                    _individualTasks
                                        .where(
                                          (task) =>
                                              task['status'] == 'completed',
                                        )
                                        .toList(),
                                  ),
                                  const SizedBox(height: 16),
                                ],

                                // Ongoing Users - Horizontal Scroll
                                if (_getOngoingCount() > 0) ...[
                                  _buildUserStatusSection(
                                    'Ongoing',
                                    Colors.orange,
                                    _individualTasks
                                        .where(
                                          (task) => task['status'] == 'ongoing',
                                        )
                                        .toList(),
                                  ),
                                  const SizedBox(height: 16),
                                ],

                                // Not Started Users - Horizontal Scroll
                                if (_getNotCompletedCount() > 0) ...[
                                  _buildUserStatusSection(
                                    'Not Started',
                                    Colors.red,
                                    _individualTasks
                                        .where(
                                          (task) =>
                                              task['status'] == 'not_completed',
                                        )
                                        .toList(),
                                  ),
                                ],
                              ],
                            ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
