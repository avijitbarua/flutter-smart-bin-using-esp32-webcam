import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'Database/database_helper.dart'; // Make sure this import path is correct

class TicketScreen extends StatefulWidget {
  const TicketScreen({super.key});

  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  int _currentPoints = 0;
  Map<String, dynamic>? _user;
  bool _isLoading = true;
  bool _isBuying = false;

  // --- NEW: To track purchased tickets ---
  Set<String> _purchasedTicketNames = {};

  // --- List of Bangladesh Parks, Zoos, and Museums ---
  final List<Map<String, dynamic>> _ticketOptions = [
    {
      'name': 'Bangladesh National Zoo, Mirpur',
      'type': 'Zoo',
      'icon': Icons.pets_rounded,
      'color': Colors.orange[800],
      'price': 200,
    },
    {
      'name': 'Ramna Park, Dhaka',
      'type': 'Park',
      'icon': Icons.park_rounded,
      'color': Colors.green[700],
      'price': 150,
    },
    {
      'name': 'National Botanical Garden, Mirpur',
      'type': 'Park',
      'icon': Icons.local_florist_rounded,
      'color': Colors.lightGreen[600],
      'price': 150,
    },
    {
      'name': 'Ahsan Manzil Museum',
      'type': 'Museum',
      'icon': Icons.museum_rounded,
      'color': Colors.pink[700],
      'price': 180,
    },
    {
      'name': 'Lalbagh Fort',
      'type': 'Historical Site',
      'icon': Icons.fort_rounded,
      'color': Colors.brown[600],
      'price': 180,
    },
    {
      'name': 'National Museum, Shahbagh',
      'type': 'Museum',
      'icon': Icons.museum_outlined,
      'color': Colors.indigo[700],
      'price': 200,
    },
    {
      'name': 'Bangabandhu Military Museum',
      'type': 'Museum',
      'icon': Icons.military_tech_rounded,
      'color': Colors.blueGrey[700],
      'price': 200,
    },
    {
      'name': 'Shishu Park, Shahbagh',
      'type': 'Kids Park',
      'icon': Icons.child_friendly_rounded,
      'color': Colors.blue[600],
      'price': 120,
    },
    {
      'name': 'Sonargaon Folk Art Museum',
      'type': 'Historical Site',
      'icon': Icons.palette_rounded,
      'color': Colors.deepOrange[600],
      'price': 250,
    },
    {
      'name': 'Hatirjheel Boat Ride',
      'type': 'Activity',
      'icon': Icons.directions_boat_rounded,
      'color': Colors.teal[600],
      'price': 100,
    },
    {
      'name': 'Baldha Garden, Wari',
      'type': 'Park',
      'icon': Icons.local_florist_outlined,
      'color': Colors.purple[600],
      'price': 150,
    },
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    final args =
    ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;

    Map<String, dynamic>? user = args?['user'] as Map<String, dynamic>?;

    if (user == null) {
      final userId = await DatabaseHelper.instance.getLoggedInUserId();
      if (userId != null) {
        user = await DatabaseHelper.instance.getUserById(userId);
      }
    }

    if (user != null) {
      final userId = user['id'] as int;
      // Fetch points and purchased tickets in parallel
      final dataFuture = DatabaseHelper.instance.getUserData(userId);
      final ticketsFuture = DatabaseHelper.instance.getPurchasedTickets(userId);

      final [data, tickets] = await Future.wait([dataFuture, ticketsFuture]);

      if (mounted) {
        setState(() {
          _user = user;
          _currentPoints =
              (data as Map<String, dynamic>)['points'] as int? ?? 0;
          // Store just the names for easy lookup
          _purchasedTicketNames = (tickets as List<Map<String, dynamic>>)
              .map((t) => t['ticket_name'] as String)
              .toSet();
          _isLoading = false;
        });
      }
    } else {
      // Handle no user
      setState(() => _isLoading = false);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please log in to continue')),
        );
        Navigator.pushReplacementNamed(context, '/login');
      });
    }
  }

  // --- Show confirmation before buying ---
  Future<void> _showPurchaseDialog(Map<String, dynamic> ticket) async {
    final int price = ticket['price'] as int;

    if (_currentPoints < price) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You do not have enough points to buy this ticket.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    // --- MODIFIED: Returns the new ticket map on success ---
    final newTicket = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16.0)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                left: 24,
                right: 24,
                top: 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Confirm Purchase',
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Buy 1 ticket for ${ticket['name']}?',
                    style: const TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 16),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.eco_rounded, color: Colors.grey[600]),
                    title: const Text('Price'),
                    trailing: Text(
                      '$price Points',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.account_balance_wallet_rounded,
                        color: Colors.grey[600]),
                    title: const Text('Your New Balance'),
                    trailing: Text(
                      '${_currentPoints - price} Points',
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.green),
                    ),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: _isBuying
                        ? null
                        : () async {
                      setModalState(() => _isBuying = true);

                      // --- MODIFIED: Call new DB method ---
                      final purchasedTicket = await DatabaseHelper.instance
                          .buyTicket(_user!['id'] as int, ticket);

                      if (purchasedTicket != null) {
                        // Update local state
                        setState(() {
                          _currentPoints -= price;
                          _purchasedTicketNames
                              .add(ticket['name'] as String);
                        });
                        setModalState(() => _isBuying = false);
                        Navigator.pop(
                            ctx, purchasedTicket); // Close sheet, return NEW ticket
                      } else {
                        // Handle error
                        setModalState(() => _isBuying = false);
                        Navigator.pop(ctx, null);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                                'Purchase failed. Please try again.'),
                            backgroundColor: Colors.red,
                          ),
                        );
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                      backgroundColor: Colors.green,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12.0),
                      ),
                    ),
                    child: _isBuying
                        ? const SizedBox(
                      height: 24,
                      width: 24,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 3,
                      ),
                    )
                        : const Text(
                      'Confirm & Buy',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            );
          },
        );
      },
    );

    // --- MODIFIED: Navigate to E-Ticket screen on success ---
    if (newTicket != null && mounted) {
      Navigator.pushNamed(
        context,
        '/e_ticket',
        arguments: {'ticket': newTicket, 'user': _user},
      );
    }
  }

  // --- Helper to build the ticket cards ---
  Widget _buildTicketCard(Map<String, dynamic> ticket) {
    final int price = ticket['price'] as int;
    // --- NEW: Check if purchased ---
    final bool isPurchased =
    _purchasedTicketNames.contains(ticket['name'] as String);

    return Card(
      elevation: 2.0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.0),
      ),
      margin: const EdgeInsets.only(bottom: 12.0),
      child: InkWell(
        // Disable tap if already purchased
        onTap: isPurchased ? null : () => _showPurchaseDialog(ticket),
        borderRadius: BorderRadius.circular(12.0),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  color: (ticket['color'] as Color).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10.0),
                ),
                child: Icon(ticket['icon'] as IconData,
                    size: 28.0, color: ticket['color'] as Color),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ticket['name'] as String,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ticket['type'] as String,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // --- NEW: Show "Purchased" or Price ---
              if (isPurchased)
                Chip(
                  label: const Text(
                    'Purchased',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.black54,
                    ),
                  ),
                  backgroundColor: Colors.grey[200],
                  avatar:
                  Icon(Icons.check_circle, color: Colors.black54, size: 16),
                )
              else
                Chip(
                  label: Text(
                    '$price Pts',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.green[800],
                    ),
                  ),
                  backgroundColor: Colors.green.withOpacity(0.1),
                  avatar: Icon(Icons.eco_rounded,
                      color: Colors.green[800], size: 16),
                ),
            ],
          ),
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
          'Buy Tickets',
          style: TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.bold,
          ),
        ),
        elevation: 0,
        backgroundColor: Colors.transparent,
        iconTheme: const IconThemeData(color: Colors.black87),
        actions: [
          // --- NEW: Button to "My Tickets" page ---
          IconButton(
            icon: const Icon(Icons.confirmation_number_rounded),
            onPressed: () {
              Navigator.pushNamed(context, '/my_tickets',
                  arguments: {'user': _user});
            },
            tooltip: 'My Tickets',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // --- 1. Your Points Card ---
              Card(
                elevation: 4.0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16.0),
                ),
                color: Colors.green[600],
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Row(
                    children: [
                      Icon(Icons.eco_rounded,
                          color: Colors.white, size: 50),
                      const SizedBox(width: 20),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your Available Points',
                            style: TextStyle(
                              fontSize: 18,
                              color: Colors.white.withOpacity(0.9),
                            ),
                          ),
                          Text(
                            '$_currentPoints',
                            style: const TextStyle(
                              fontSize: 40,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 32),

              // --- 2. Foundations List ---
              Text(
                'Redeem for Entry Tickets',
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _ticketOptions.length,
                itemBuilder: (context, index) {
                  return _buildTicketCard(_ticketOptions[index]);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

