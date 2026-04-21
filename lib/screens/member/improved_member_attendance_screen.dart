import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../services/improved_attendance_service.dart';

class ImprovedMemberAttendanceScreen extends StatefulWidget {
  const ImprovedMemberAttendanceScreen({super.key});

  @override
  State<ImprovedMemberAttendanceScreen> createState() =>
      _ImprovedMemberAttendanceScreenState();
}

class _ImprovedMemberAttendanceScreenState
    extends State<ImprovedMemberAttendanceScreen> {
  // ─── Services ─────────────────────────────────────────────────────────────
  final ImprovedAttendanceService _attendanceService =
      ImprovedAttendanceService();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // ─── State ────────────────────────────────────────────────────────────────
  Map<String, dynamic>? _attendanceStats;
  bool _isLoading = true;

  // ─── Lifecycle ────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _loadAttendanceStats();
  }

  // ─── Data Loading ─────────────────────────────────────────────────────────
  Future<void> _loadAttendanceStats() async {
    setState(() => _isLoading = true);

    try {
      final userId = _auth.currentUser!.uid;
      final stats = await _attendanceService.getUserAttendanceStats(userId);
      setState(() {
        _attendanceStats = stats;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading attendance: $e')),
        );
      }
    }
  }

  // ─── Helpers ──────────────────────────────────────────────────────────────
  Color _getPercentageColor(double percentage) {
    if (percentage >= 75) return Colors.green;
    if (percentage >= 50) return Colors.orange;
    return Colors.red;
  }

  // ─── Build ────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Attendance'),
        backgroundColor: const Color(0xFFFFE6C9),
        foregroundColor: Colors.black,
      ),

      // ── Gradient Background ──
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF1C2759),
              Color(0xFF3A4BAF),
            ],
          ),
        ),
        child: _isLoading
            // Loading State
            ? const Center(
                child: CircularProgressIndicator(color: Colors.white),
              )
            // Error State
            : _attendanceStats == null
                ? const Center(
                    child: Text(
                      'Unable to load attendance data',
                      style: TextStyle(color: Colors.white),
                    ),
                  )
                // Data State
                : RefreshIndicator(
                    onRefresh: _loadAttendanceStats,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          // ── ATTENDANCE OVERVIEW CARD ───────────────────
                          _buildOverviewCard(),
                          const SizedBox(height: 20),

                          // ── INFO CARD ──────────────────────────────────
                          _buildInfoCard(),
                        ],
                      ),
                    ),
                  ),
      ),
    );
  }

  // ─── Overview Card ────────────────────────────────────────────────────────
  Widget _buildOverviewCard() {
    final percentage =
        _attendanceStats!['attendancePercentage'] as double;
    final statusColor = _getPercentageColor(percentage);

    return Card(
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Text(
              'Attendance Overview',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),

            // Circular Percentage Display
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: statusColor.withOpacity(0.2),
                border: Border.all(color: statusColor, width: 3),
              ),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${percentage.toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                    const Text(
                      'Attendance',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Stats Row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _StatCard(
                  label: 'Total Events',
                  value: '${_attendanceStats!['totalEvents']}',
                  icon: Icons.event,
                  color: Colors.blue,
                ),
                _StatCard(
                  label: 'Attended',
                  value: '${_attendanceStats!['attendedEvents']}',
                  icon: Icons.check_circle,
                  color: Colors.green,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ─── Info Card ────────────────────────────────────────────────────────────
  Widget _buildInfoCard() {
    return Card(
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // FIX: was closed with ] instead of ) — now correctly closed with )
            Row(
              children: [
                const Icon(Icons.info_outline, color: Colors.blue, size: 20),
                const SizedBox(width: 8),
                const Text(
                  'How is this calculated?',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),

            const Text(
              'Your attendance percentage is calculated based only on events '
              'where you are included. Events where you are excluded are not '
              'counted in the total.',
              style: TextStyle(color: Colors.grey, height: 1.4),
            ),
            const SizedBox(height: 8),

            const Text(
              'Formula: (Events Attended ÷ Events Included) × 100',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Reusable Stat Card Widget ────────────────────────────────────────────────
class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }
}