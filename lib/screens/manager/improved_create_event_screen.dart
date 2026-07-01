import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ImprovedCreateEventScreen extends StatefulWidget {
  const ImprovedCreateEventScreen({super.key});

  @override
  State<ImprovedCreateEventScreen> createState() => _ImprovedCreateEventScreenState();
}

class _ImprovedCreateEventScreenState extends State<ImprovedCreateEventScreen> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _referenceController = TextEditingController();

  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  
  // Member selection
  bool _includeAllMembers = true;
  List<Map<String, dynamic>> _allMembers = [];
  final Set<String> _selectedMembers = {};
  final Set<String> _excludedMembers = {};

  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  Future<void> _loadMembers() async {
    final membersSnapshot = await FirebaseFirestore.instance
        .collection('users')
        .where('role', whereIn: ['member', 'manager'])
        .get();
    
    setState(() {
      _allMembers = membersSnapshot.docs.map((doc) {
        final data = doc.data();
        return {
          'uid': doc.id,
          'name': data['name'] ?? data['email'] ?? 'Unknown',
          'email': data['email'] ?? '',
          'role': data['role'] ?? 'member',
        };
      }).toList();
    });
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime(2100),
      initialDate: DateTime.now(),
    );

    if (date != null) {
      setState(() => _selectedDate = date);
    }
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );

    if (time != null) {
      setState(() => _selectedTime = time);
    }
  }

  Future<void> _createEvent() async {
    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();
    final reference = _referenceController.text.trim();
    final createdBy = FirebaseAuth.instance.currentUser!.uid;

    if (title.isEmpty ||
        description.isEmpty ||
        reference.isEmpty ||
        _selectedDate == null ||
        _selectedTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill all fields')),
      );
      return;
    }

    // Validate member selection
    if (!_includeAllMembers && _selectedMembers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least one member')),
      );
      return;
    }

    setState(() => _loading = true);

    try {
      await FirebaseFirestore.instance.collection('events').add({
        'title': title,
        'description': description,
        'reference': reference,
        'eventDate': Timestamp.fromDate(_selectedDate!),
        'eventTime': _selectedTime!.format(context),
        'createdBy': createdBy,
        'createdAt': FieldValue.serverTimestamp(),
        'presentCount': 0,
        'absentCount': 0,
        'includeAllMembers': _includeAllMembers,
        'includedMembers': _includeAllMembers ? [] : _selectedMembers.toList(),
        'excludedMembers': _includeAllMembers && _excludedMembers.isNotEmpty 
            ? _excludedMembers.toList() 
            : [],
      });

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Event created successfully')),
      );

      Navigator.pop(context);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toggleMemberSelection(String uid, bool isSelected) {
    setState(() {
      if (isSelected) {
        _selectedMembers.add(uid);
        _excludedMembers.remove(uid);
      } else {
        _selectedMembers.remove(uid);
        _excludedMembers.add(uid);
      }
    });
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _referenceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Event')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            /// EVENT TITLE
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: 'Event Title',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            /// DESCRIPTION
            TextField(
              controller: _descriptionController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Description',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            /// REFERENCE
            TextField(
              controller: _referenceController,
              decoration: const InputDecoration(
                labelText: 'Reference (link / note)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),

            /// DATE & TIME
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today),
                    label: Text(
                      _selectedDate == null
                          ? 'Select Date'
                          : _selectedDate!.toLocal().toString().split(' ')[0],
                    ),
                    onPressed: _pickDate,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.access_time),
                    label: Text(
                      _selectedTime == null
                          ? 'Select Time'
                          : _selectedTime!.format(context),
                    ),
                    onPressed: _pickTime,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            /// MEMBER SECTION
            const Text(
              'Member Selection',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),

            /// INCLUDE ALL MEMBERS TOGGLE
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Switch(
                          value: _includeAllMembers,
                          onChanged: (value) {
                            setState(() {
                              _includeAllMembers = value;
                              if (value) {
                                _selectedMembers.clear();
                                _excludedMembers.clear();
                              }
                            });
                          },
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Include all members by default',
                          style: TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ],
                    ),
                    if (_includeAllMembers) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'All members will be included. You can exclude specific members below:',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            /// MEMBER LIST
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _includeAllMembers ? 'Exclude Members' : 'Include Members',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      
                      Expanded(
                        child: ListView.builder(
                          itemCount: _allMembers.length,
                          itemBuilder: (context, index) {
                            final member = _allMembers[index];
                            final uid = member['uid'] as String;
                            final isSelected = _includeAllMembers 
                                ? !_excludedMembers.contains(uid)
                                : _selectedMembers.contains(uid);
                            
                            return CheckboxListTile(
                              title: Text(
                                '${member['name']} (${member['role']})',
                                style: const TextStyle(fontSize: 14),
                              ),
                              subtitle: Text(member['email']),
                              value: isSelected,
                              onChanged: (value) {
                                if (value != null) {
                                  _toggleMemberSelection(uid, value);
                                }
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),

            /// CREATE BUTTON
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _loading ? null : _createEvent,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blue,
                  foregroundColor: Colors.white,
                ),
                child: _loading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text(
                        'Create Event',
                        style: TextStyle(fontSize: 16),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
