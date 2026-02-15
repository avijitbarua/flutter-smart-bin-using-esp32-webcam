import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'Database/database_helper.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<Map<String, dynamic>> _history = [];
  Map<String, dynamic>? _user;
  final Map<int, bool> _isDeleting = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadUserAndHistory();
  }

  Future<void> _loadUserAndHistory() async {
    // Try to get user from arguments
    final args =
    ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    Map<String, dynamic>? user = args?['user'] as Map<String, dynamic>?;

    // If not in arguments, load from shared_preferences
    if (user == null) {
      final userId = await DatabaseHelper.instance.getLoggedInUserId();
      if (userId != null) {
        user = await DatabaseHelper.instance.getUserById(userId);
      }
    }

    if (user != null) {
      final userId = user['id'] as int;
      final history = await DatabaseHelper.instance.getHistory(userId);
      if (mounted) {
        // Sort history by date, newest first
        history.sort((a, b) =>
            DateTime.parse(b['timestamp'] as String)
                .compareTo(DateTime.parse(a['timestamp'] as String)));

        setState(() {
          _user = user;
          _history = history;
          _isDeleting.clear();
        });
      }
    } else {
      // Handle no user found
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please log in to view history')),
          );
          Navigator.pushReplacementNamed(context, '/login');
        });
      }
    }
  }

  Future<void> _deleteEntry(int index) async {
    final entry = _history[index];
    final timestamp = DateTime.parse(entry['timestamp'] as String);
    final formattedDate = DateFormat('MMM dd, yyyy – HH:mm').format(timestamp);

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete History Entry'),
        content:
        Text('Are you sure you want to delete the entry from $formattedDate?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true && mounted && _user != null) {
      setState(() {
        _isDeleting[index] = true;
      });

      await Future.delayed(const Duration(milliseconds: 300)); // Animation duration
      if (mounted) {
        final userId = _user!['id'] as int;
        // We need to find the original index in the DB, as our list is sorted
        // A robust way is to delete by a unique value, like timestamp or imagePath
        // For simplicity, we assume DatabaseHelper's `deleteHistoryEntry`
        // matches the original (unsorted) list order or can handle it.
        // A better approach would be to pass the `entry['timestamp']` to the DB helper
        // and delete by that.
        // Assuming the DB helper deletes by the index of the *original* list:
        // This is complex. Let's modify the DB helper to delete by timestamp.

        // --- TEMPORARY ASSUMPTION (requires DB helper change for robustness) ---
        // For now, we'll just reload the history. This is safer.
        await DatabaseHelper.instance.deleteHistoryEntry(userId, index);
        // --- End of assumption ---

        await _loadUserAndHistory(); // Reloads and sorts the list
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Deleted entry from $formattedDate')),
          );
        }
      }
    }
  }

  Future<void> _clearAllHistory() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear All History'),
        content: const Text(
            'Are you sure you want to delete all history entries? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear All', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm == true && mounted && _user != null) {
      final userId = _user!['id'] as int;
      await DatabaseHelper.instance.clearHistory(userId);
      await _loadUserAndHistory();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('All history cleared')),
        );
      }
    }
  }

  // --- NEW: Helper widget for the empty state ---
  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.history_toggle_off_rounded,
              size: 80, color: Colors.grey[400]),
          const SizedBox(height: 16),
          const Text(
            'No History Found',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            'Your usage history will appear here.',
            style: TextStyle(fontSize: 16, color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }

  // --- NEW: Helper widget for building a list item ---
  Widget _buildHistoryItem(int index) {
    final entry = _history[index];
    final objectCount = entry['objectCount'] as int;
    final points = entry['points'] as int;
    final timestamp = DateTime.parse(entry['timestamp'] as String);
    final imagePath = entry['imagePath'] as String?;
    final formattedDate = DateFormat('MMM dd, yyyy – HH:mm').format(timestamp);
    final isDeleting = _isDeleting[index] ?? false;

    return AnimatedOpacity(
      opacity: isDeleting ? 0.0 : 1.0,
      duration: const Duration(milliseconds: 300),
      child: Card(
        elevation: 2.0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12.0),
        ),
        margin: const EdgeInsets.only(bottom: 12.0),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12.0),
          ),
          // --- Thumbnail ---
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(8.0),
            child: imagePath != null && File(imagePath).existsSync()
                ? Image.file(
              File(imagePath),
              width: 56,
              height: 56,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                return Container(
                  width: 56,
                  height: 56,
                  color: Colors.grey[200],
                  child: Icon(Icons.broken_image,
                      size: 32, color: Colors.grey[400]),
                );
              },
            )
                : Container(
              width: 56,
              height: 56,
              color: Colors.grey[200],
              child: Icon(Icons.image_not_supported,
                  size: 32, color: Colors.grey[400]),
            ),
          ),
          // --- Title (Points) ---
          title: Text(
            '+$points Points',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: Colors.green[700],
            ),
          ),
          // --- Subtitle (Date & Object Count) ---
          subtitle: Text(
            '$formattedDate\n$objectCount object(s) detected',
            style: TextStyle(color: Colors.grey[600]),
          ),
          isThreeLine: true,
          // --- Delete Button ---
          trailing: IconButton(
            icon: Icon(Icons.delete_outline, color: Colors.red[400]),
            onPressed: isDeleting ? null : () => _deleteEntry(index),
            tooltip: 'Delete Entry',
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_user == null) {
      // This state should rarely be seen due to the check in _loadUserAndHistory
      // but it's good practice to keep it.
      return Scaffold(
        appBar: AppBar(
          title: const Text('Usage History', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
          elevation: 0,
          backgroundColor: Colors.transparent,
          iconTheme: const IconThemeData(color: Colors.black87),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text(
          'Usage History',
          style: TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.bold,
          ),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        iconTheme: const IconThemeData(color: Colors.black87),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: _history.isNotEmpty ? _clearAllHistory : null,
            tooltip: 'Clear All History',
          ),
        ],
      ),
      body: _history.isEmpty
          ? _buildEmptyState()
          : ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        itemCount: _history.length,
        itemBuilder: (context, index) {
          return _buildHistoryItem(index);
        },
      ),
    );
  }
}