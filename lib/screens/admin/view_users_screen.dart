import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../../services/auth_service.dart';
import 'add_past_member_screen.dart';

class ViewUsersScreen extends StatelessWidget {
  final String role;
  final String title;

  const ViewUsersScreen({
    super.key,
    required this.role,
    required this.title,
  });

  /// Extract IIC number from name string (e.g., "Tejhashwini CB (IIC8.0-SC-001)" -> "IIC8.0-SC-001")
  String? extractIicNumber(String name) {
    final regex = RegExp(r'IIC[\d.]+-SC-\d+');
    final match = regex.firstMatch(name);
    return match?.group(0);
  }

  /// Sort users by IIC number
  List<QueryDocumentSnapshot> sortUsersByIicNumber(List<QueryDocumentSnapshot> users) {
    final sortedUsers = List<QueryDocumentSnapshot>.from(users);
    
    sortedUsers.sort((a, b) {
      final dataA = a.data() as Map<String, dynamic>;
      final dataB = b.data() as Map<String, dynamic>;
      
      final nameA = dataA['name'] ?? '';
      final nameB = dataB['name'] ?? '';
      
      final iicA = extractIicNumber(nameA);
      final iicB = extractIicNumber(nameB);
      
      // If both have IIC numbers, compare them
      if (iicA != null && iicB != null) {
        return iicA.compareTo(iicB);
      }
      
      // If only one has IIC number, put the one with IIC number first
      if (iicA != null) return -1;
      if (iicB != null) return 1;
      
      // If neither has IIC number, sort by name alphabetically
      return nameA.compareTo(nameB);
    });
    
    return sortedUsers;
  }

  /// Format timestamp for display
  String _formatTimestamp(Timestamp? timestamp) {
    if (timestamp == null) return 'Unknown';
    final date = timestamp.toDate();
    return '${date.day}/${date.month}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final authService = AuthService();

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => AddPastMemberScreen(
                role: role,
                title: title,
              ),
            ),
          );
        },
        backgroundColor: const Color(0xFF1F2A60),
        icon: const Icon(Icons.person_add, color: Colors.white),
        label: Text(
          'Add Past ${role == 'manager' ? 'Manager' : 'Member'}',
          style: const TextStyle(color: Colors.white),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .where('role', isEqualTo: role)
            .snapshots(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!snap.hasData || snap.data!.docs.isEmpty) {
            return const Center(child: Text('No users found'));
          }

          final allUsers = snap.data!.docs;
          
          // Separate active and past users
          final activeUsers = allUsers.where((doc) {
            final data = doc.data() as Map<String, dynamic>;
            return data['membershipStatus'] != 'past';
          }).toList();
          
          final pastUsers = allUsers.where((doc) {
            final data = doc.data() as Map<String, dynamic>;
            return data['membershipStatus'] == 'past';
          }).toList();

          // Sort both lists by IIC number
          final sortedActiveUsers = sortUsersByIicNumber(activeUsers);
          final sortedPastUsers = sortUsersByIicNumber(pastUsers);

          return Column(
            children: [
              // Active Members Section
              if (sortedActiveUsers.isNotEmpty) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  color: Colors.green.withOpacity(0.1),
                  child: Text(
                    'Active ${role == 'manager' ? 'Managers' : 'Members'} (${sortedActiveUsers.length})',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                    ),
                  ),
                ),
                Expanded(
                  flex: sortedPastUsers.isEmpty ? 1 : 2,
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: sortedActiveUsers.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      return _buildUserTile(
                        context,
                        sortedActiveUsers[i],
                        authService,
                        isActive: true,
                      );
                    },
                  ),
                ),
              ],

              // Past Members Section
              if (sortedPastUsers.isNotEmpty) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  color: Colors.red.withOpacity(0.1),
                  child: Text(
                    'Past ${role == 'manager' ? 'Managers' : 'Members'} (${sortedPastUsers.length})',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.red,
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: sortedPastUsers.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      return _buildUserTile(
                        context,
                        sortedPastUsers[i],
                        authService,
                        isActive: false,
                      );
                    },
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildUserTile(
    BuildContext context,
    QueryDocumentSnapshot doc,
    AuthService authService, {
    required bool isActive,
  }) {
    final data = doc.data() as Map<String, dynamic>;
    final String uid = doc.id;
    final String name = data['name'] ?? 'Unnamed User';
    final String email = data['email'] ?? 'No email';
    final bool isManualPastMember = data['isManualPastMember'] ?? false;

    return ListTile(
      leading: Stack(
        children: [
          CircleAvatar(
            backgroundColor: isActive ? Colors.green : Colors.grey,
            child: Icon(
              Icons.person,
              color: Colors.white,
            ),
          ),
          if (!isActive && isManualPastMember)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 12,
                height: 12,
                decoration: const BoxDecoration(
                  color: Colors.orange,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.add,
                  size: 8,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              name,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: isActive ? Colors.black : Colors.grey[600],
                decoration: isActive ? null : TextDecoration.lineThrough,
              ),
            ),
          ),
          if (!isActive && isManualPastMember)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.orange, width: 0.5),
              ),
              child: Text(
                'Manual',
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.orange[700],
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            email,
            style: TextStyle(
              color: isActive ? Colors.black54 : Colors.grey[500],
            ),
          ),
          if (!isActive)
            Text(
              'Status changed: ${_formatTimestamp(data['statusChangedAt'])}',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[600],
                fontStyle: FontStyle.italic,
              ),
            ),
        ],
      ),
      trailing: isActive
          ? IconButton(
              icon: const Icon(Icons.delete, color: Colors.red),
              onPressed: () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Mark as Past Member'),
                    content: Text(
                      'Are you sure you want to mark $name as a past member?',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.orange,
                        ),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Mark as Past'),
                      ),
                    ],
                  ),
                );

                if (confirm == true) {
                  await authService.markUserAsPast(uid: uid);

                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('$name marked as past member'),
                    ),
                  );
                }
              },
            )
          : IconButton(
              icon: const Icon(Icons.restore, color: Colors.green),
              onPressed: () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Restore Member'),
                    content: Text(
                      'Are you sure you want to restore $name as an active member?',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                        ),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Restore'),
                      ),
                    ],
                  ),
                );

                if (confirm == true) {
                  await authService.restoreUserToActive(uid: uid);

                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('$name restored as active member'),
                    ),
                  );
                }
              },
            ),
    );
  }
}