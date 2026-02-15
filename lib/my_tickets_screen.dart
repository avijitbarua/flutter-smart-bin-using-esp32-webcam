import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'Database/database_helper.dart'; // Make sure this path is correct

class MyTicketsScreen extends StatefulWidget {
  const MyTicketsScreen({super.key});

  @override
  State<MyTicketsScreen> createState() => _MyTicketsScreenState();
}

class _MyTicketsScreenState extends State<MyTicketsScreen> {
  Map<String, dynamic>? _user;
  List<Map<String, dynamic>> _purchasedTickets = [];
  bool _isLoading = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadUserAndTickets();
  }

  Future<void> _loadUserAndTickets() async {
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
      final tickets = await DatabaseHelper.instance.getPurchasedTickets(userId);
      if (mounted) {
        setState(() {
          _user = user;
          _purchasedTickets = tickets;
          _isLoading = false;
        });
      }
    } else {
      // Handle no user found
      if (mounted) {
        setState(() => _isLoading = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please log in to view your tickets')),
          );
          Navigator.pushReplacementNamed(context, '/login');
        });
      }
    }
  }

  // --- Helper widget for the empty state ---
  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.local_activity_outlined,
              size: 80, color: Colors.grey[400]),
          const SizedBox(height: 16),
          const Text(
            'No Tickets Purchased',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            'Buy tickets from the store to see them here.',
            style: TextStyle(fontSize: 16, color: Colors.grey[600]),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
            ),
            onPressed: () {
              Navigator.pushNamed(
                  context,
                  '/tickets',
                  // We need to pass user and points, but we don't have points here
                  // A better approach: tickets screen should load its own points
                  // For now, just pass the user
                  arguments: {'user': _user}
              );
            },
            child: const Text('Go to Ticket Store'),
          ),
        ],
      ),
    );
  }

  // --- Helper widget for building a ticket card ---
  Widget _buildTicketCard(Map<String, dynamic> ticket) {
    final purchaseDate =
    DateTime.parse(ticket['purchase_date'] as String);
    final formattedDate =
    DateFormat('MMM dd, yyyy – HH:mm').format(purchaseDate);

    return Card(
      elevation: 2.0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.0),
      ),
      margin: const EdgeInsets.only(bottom: 12.0),
      child: InkWell(
        onTap: () {
          // Navigate to the full E-Ticket screen
          Navigator.pushNamed(
            context,
            '/e_ticket',
            arguments: {'ticket': ticket, 'user': _user},
          );
        },
        borderRadius: BorderRadius.circular(12.0),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12.0),
          ),
          leading: Container(
            padding: const EdgeInsets.all(10.0),
            decoration: BoxDecoration(
              color: Colors.green.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10.0),
            ),
            child:
            Icon(Icons.confirmation_number_rounded, color: Colors.green[700]),
          ),
          title: Text(
            ticket['ticket_name'] as String,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Text(
            'Purchased: $formattedDate\nCode: ${ticket['ticket_code']}',
            style: TextStyle(color: Colors.grey[600]),
          ),
          trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 18),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text(
          'My Tickets',
          style: TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.bold,
          ),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        iconTheme: const IconThemeData(color: Colors.black87),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _purchasedTickets.isEmpty
          ? _buildEmptyState()
          : ListView.builder(
        padding: const EdgeInsets.symmetric(
            horizontal: 16.0, vertical: 8.0),
        itemCount: _purchasedTickets.length,
        itemBuilder: (context, index) {
          return _buildTicketCard(_purchasedTickets[index]);
        },
      ),
    );
  }
}
