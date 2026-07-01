import 'package:flutter/material.dart';
import '../../models/task_model.dart';
import '../../services/task_service.dart';
import 'task_detail_view_screen.dart';

class TaskManagementScreen extends StatefulWidget {
  const TaskManagementScreen({super.key});

  @override
  State<TaskManagementScreen> createState() => _TaskManagementScreenState();
}

class _TaskManagementScreenState extends State<TaskManagementScreen> {
  final TaskService _taskService = TaskService();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _dueDateController = TextEditingController();

  String? _selectedUserId;
  List<Map<String, dynamic>> _users = [];
  bool _isLoading = false;
  bool _assignToAll = false;

  @override
  void initState() {
    super.initState();
    _loadUsers();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _dueDateController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    final users = await _taskService.getAllUsers();
    setState(() {
      _users = users
          .where(
            (user) => user['role'] == 'member' || user['role'] == 'manager',
          )
          .toList();
    });
  }

  Future<void> _createTask() async {
    if (_assignToAll) {
      if (_titleController.text.trim().isEmpty ||
          _descriptionController.text.trim().isEmpty) {
        _showMessage('Please fill title and description', Colors.orange);
        return;
      }

      setState(() => _isLoading = true);

      try {
        DateTime? dueDate;
        if (_dueDateController.text.isNotEmpty) {
          dueDate = DateTime.parse(_dueDateController.text);
        }

        await _taskService.createTask(
          title: _titleController.text.trim(),
          description: _descriptionController.text.trim(),
          assignedUserId: 'all_users',
          dueDate: dueDate,
        );

        _clearForm();
        _showMessage('Task created for all users successfully', Colors.green);
      } catch (e) {
        _showMessage('Failed to create task: $e', Colors.red);
      } finally {
        setState(() => _isLoading = false);
      }
    } else {
      if (_titleController.text.trim().isEmpty ||
          _descriptionController.text.trim().isEmpty ||
          _selectedUserId == null) {
        _showMessage('Please fill all required fields', Colors.orange);
        return;
      }

      setState(() => _isLoading = true);

      try {
        DateTime? dueDate;
        if (_dueDateController.text.isNotEmpty) {
          dueDate = DateTime.parse(_dueDateController.text);
        }

        await _taskService.createTask(
          title: _titleController.text.trim(),
          description: _descriptionController.text.trim(),
          assignedUserId: _selectedUserId!,
          dueDate: dueDate,
        );

        _clearForm();
        _showMessage('Task created successfully', Colors.green);
      } catch (e) {
        _showMessage('Failed to create task: $e', Colors.red);
      } finally {
        setState(() => _isLoading = false);
      }
    }
  }

  void _clearForm() {
    _titleController.clear();
    _descriptionController.clear();
    _dueDateController.clear();
    setState(() => _selectedUserId = null);
  }

  void _showMessage(String message, Color color) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), backgroundColor: color));
  }

  Future<void> _selectDueDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (date != null) {
      setState(() {
        _dueDateController.text = date.toIso8601String().split('T')[0];
      });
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
    if (userId == 'all_users') return 'All Users';
    final user = _users.firstWhere(
      (u) => u['uid'] == userId,
      orElse: () => {'name': 'Unknown User'},
    );
    return user['name'] ?? 'Unknown User';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFFFFE6C9),
        elevation: 0,
        title: const Text(
          'Task Management',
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
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── CREATE TASK FORM CARD ──────────────────────────────────
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Create New Task',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 16),

                        TextField(
                          controller: _titleController,
                          decoration: const InputDecoration(
                            labelText: 'Task Title *',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),

                        TextField(
                          controller: _descriptionController,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: 'Description *',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),

                        // FIX 2: Removed duplicate `value!` — just use `value`
                        CheckboxListTile(
                          title: const Text('Assign to All Users'),
                          value: _assignToAll,
                          onChanged: (value) {
                            setState(() {
                              _assignToAll = value!;
                              if (value) _selectedUserId = null; // ← fixed
                            });
                          },
                        ),
                        const SizedBox(height: 12),

                        if (!_assignToAll) ...[
                          DropdownButtonFormField<String>(
                            initialValue: _selectedUserId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Assign to User *',
                              border: OutlineInputBorder(),
                            ),
                            items: _users.map((user) {
                              return DropdownMenuItem<String>(
                                value: user['uid'] as String,
                                child: Text(
                                  '${user['name']} (${user['role']})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }).toList(),
                            onChanged: (value) {
                              setState(() => _selectedUserId = value);
                            },
                          ),
                          const SizedBox(height: 12),
                        ],

                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _dueDateController,
                                readOnly: true,
                                decoration: const InputDecoration(
                                  labelText: 'Due Date (Optional)',
                                  border: OutlineInputBorder(),
                                  suffixIcon: Icon(Icons.calendar_today),
                                ),
                                onTap: _selectDueDate,
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              height: 48,
                              child: ElevatedButton(
                                onPressed: _isLoading ? null : _createTask,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.blue,
                                ),
                                child: _isLoading
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text('Create Task'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                const Text(
                  'All Tasks',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 12),

                // FIX 1: Removed Expanded (invalid inside SingleChildScrollView).
                // Added shrinkWrap + NeverScrollableScrollPhysics to ListView instead.
                StreamBuilder<List<TaskModel>>(
                  stream: _taskService.getAllTasks(),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      );
                    }

                    if (snapshot.hasError) {
                      return Center(
                        child: Text(
                          'Error: ${snapshot.error}',
                          style: const TextStyle(color: Colors.white),
                        ),
                      );
                    }

                    final tasks = snapshot.data ?? [];

                    if (tasks.isEmpty) {
                      return const Center(
                        child: Text(
                          'No tasks found',
                          style: TextStyle(color: Colors.white),
                        ),
                      );
                    }

                    return ListView.builder(
                      shrinkWrap: true, // ← FIX 1a
                      physics: const NeverScrollableScrollPhysics(), // ← FIX 1b
                      itemCount: tasks.length,
                      itemBuilder: (context, index) {
                        final task = tasks[index];
                        return GestureDetector(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    TaskDetailViewScreen(task: task),
                              ),
                            );
                          },
                          child: Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          task.title,
                                          style: const TextStyle(
                                            fontSize: 16,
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
                                          color: _getStatusColor(
                                            task.status,
                                          ).withOpacity(0.2),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Text(
                                          task.status.value
                                              .replaceAll('_', ' ')
                                              .toUpperCase(),
                                          style: TextStyle(
                                            color: _getStatusColor(task.status),
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    task.description,
                                    style: const TextStyle(color: Colors.grey),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.person,
                                        size: 16,
                                        color: Colors.grey[600],
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Assigned to: ${_getUserName(task.assignedUserId)}',
                                        style: TextStyle(
                                          color: Colors.grey[600],
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (task.dueDate != null) ...[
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
                                          'Due: ${task.dueDate!.day}/${task.dueDate!.month}/${task.dueDate!.year}',
                                          style: TextStyle(
                                            color: Colors.grey[600],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                  const SizedBox(height: 12),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      IconButton(
                                        icon: const Icon(
                                          Icons.delete,
                                          color: Colors.red,
                                        ),
                                        onPressed: () async {
                                          final confirm = await showDialog<bool>(
                                            context: context,
                                            builder: (_) => AlertDialog(
                                              title: const Text('Delete Task'),
                                              content: Text(
                                                'Are you sure you want to delete "${task.title}"?',
                                              ),
                                              actions: [
                                                TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(
                                                        context,
                                                        false,
                                                      ),
                                                  child: const Text('Cancel'),
                                                ),
                                                ElevatedButton(
                                                  style:
                                                      ElevatedButton.styleFrom(
                                                        backgroundColor:
                                                            Colors.red,
                                                      ),
                                                  onPressed: () =>
                                                      Navigator.pop(
                                                        context,
                                                        true,
                                                      ),
                                                  child: const Text('Delete'),
                                                ),
                                              ],
                                            ),
                                          );

                                          if (confirm == true) {
                                            try {
                                              await _taskService.deleteTask(
                                                task.id,
                                              );
                                              _showMessage(
                                                'Task deleted successfully',
                                                Colors.green,
                                              );
                                            } catch (e) {
                                              _showMessage(
                                                'Failed to delete task: $e',
                                                Colors.red,
                                              );
                                            }
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
