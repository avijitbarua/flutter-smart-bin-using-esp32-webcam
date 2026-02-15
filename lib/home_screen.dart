import 'package:flutter/material.dart';
import 'Database/database_helper.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _points = 0;
  Map<String, dynamic>? _user;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    // Initialize minimal state, avoid context-dependent calls
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadUserData();
  }

  Future<void> _loadUserData({bool forceRefresh = false}) async {
    // Avoid reloading if already loaded and not forcing refresh
    if (_user != null && !forceRefresh) return;

    // Try to get user from arguments
    final args =
    ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    Map<String, dynamic>? user = args?['user'] as Map<String, dynamic>?;

    // If not in arguments, load from shared_preferences
    if (user == null) {
      final userId = await DatabaseHelper.instance.getLoggedInUserId();
      if (userId != null) {
        // Use the existing helper method from database_helper
        user = await DatabaseHelper.instance.getUserById(userId);
      }
    }

    if (user != null) {
      final userId = user['id'] as int;
      final data = await DatabaseHelper.instance.getUserData(userId);
      if (mounted) {
        setState(() {
          _user = user;
          _points = data['points'] as int;
          _isLoading = false;
        });
        print('HomeScreen - User loaded: $_user, Points: $_points');
      }
    } else {
      // No user logged in, redirect to login
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          print('HomeScreen - No user found, redirecting to login');
          Navigator.pushReplacementNamed(context, '/login');
        });
      }
    }
  }

  Future<void> _signOut() async {
    await DatabaseHelper.instance.clearLoggedInUserId();
    print('HomeScreen - User signed out: ${_user?['username']}');
    if (mounted) {
      Navigator.pushReplacementNamed(context, '/login');
    }
  }

  // Helper widget for navigation cards
  Widget _buildActionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 2.0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.0),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12.0),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            children: [
              // Icon
              Container(
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10.0),
                ),
                child: Icon(icon, size: 28.0, color: Colors.green[700]),
              ),
              const SizedBox(width: 16),
              // Text
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
              // Arrow
              Icon(Icons.arrow_forward_ios_rounded,
                  color: Colors.grey[400], size: 18),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(), // Simple app bar while loading
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_user == null) {
      // This part is your existing, good error-handling UI
      return Scaffold(
        appBar: AppBar(title: const Text('Smart Bin')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'Please log in to continue',
                style: TextStyle(fontSize: 18, color: Colors.red),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () =>
                    Navigator.pushReplacementNamed(context, '/login'),
                child: const Text('Go to Login'),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.grey[50], // Lighter background color
      appBar: AppBar(
        // Personalized title
        title: Text(
          'Welcome, ${_user?['username'] ?? ''} 👋',
          style: const TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.bold,
            fontSize: 22,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.black54),
            onPressed: _signOut,
            tooltip: 'Sign Out',
          ),
        ],
        // Clean, flat look
        elevation: 0,
        backgroundColor: Colors.transparent,
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // --- 1. Points Card ---
              Card(
                elevation: 4.0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16.0),
                ),
                color: Colors.green[600], // Theme color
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
                            'Your Points',
                            style: TextStyle(
                              fontSize: 18,
                              color: Colors.white.withOpacity(0.9),
                            ),
                          ),
                          Text(
                            '$_points',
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

              // --- 2. Actions Title ---
              Text(
                'Actions',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),

              // --- 3. Action ListTiles ---
              _buildActionCard(
                icon: Icons.bluetooth_searching_rounded,
                title: 'Connect & Use Bin',
                subtitle: 'Start a new disposal session',
                onTap: () {
                  print(
                      'HomeScreen - Navigating to bluetooth_scan with user: $_user');
                  Navigator.pushNamed(
                    context,
                    '/bluetooth_scan',
                    arguments: {'user': _user},
                  );
                },
              ),
              const SizedBox(height: 12),
              _buildActionCard(
                icon: Icons.history_rounded,
                title: 'View Usage History',
                subtitle: 'See your past disposals and points',
                onTap: () {
                  print('HomeScreen - Navigating to history with user: $_user');
                  Navigator.pushNamed(
                    context,
                    '/history',
                    arguments: {'user': _user},
                  );
                },
              ),
              const SizedBox(height: 12),

              // --- NEW: "My Tickets" Card ---
              _buildActionCard(
                icon: Icons.confirmation_number_rounded,
                title: 'My Tickets',
                subtitle: 'View your purchased E-Tickets',
                onTap: () {
                  print(
                      'HomeScreen - Navigating to my_tickets with user: $_user');
                  Navigator.pushNamed(
                    context,
                    '/my_tickets',
                    arguments: {'user': _user},
                  );
                },
              ),
              const SizedBox(height: 12),
              // --- End of new card ---

              _buildActionCard(
                icon: Icons.local_activity_rounded,
                title: 'Buy Tickets',
                subtitle: 'Redeem points for park & zoo entry',
                onTap: () async {
                  print(
                      'HomeScreen - Navigating to tickets with user: $_user and points: $_points');
                  // Await navigation
                  await Navigator.pushNamed(
                    context,
                    '/tickets',
                    arguments: {'user': _user, 'points': _points},
                  );
                  // After returning, force reload the user data
                  print(
                      'HomeScreen - Returned from tickets, refreshing points...');
                  _loadUserData(forceRefresh: true);
                },
              ),
              const SizedBox(height: 12),

              _buildActionCard(
                icon: Icons.card_giftcard_rounded,
                title: 'Convert Points',
                subtitle: 'Redeem your points for rewards',
                onTap: () {
                  print(
                      'HomeScreen - Navigating to convert with user: $_user');
                  Navigator.pushNamed(
                    context,
                    '/convert',
                    arguments: {'user': _user},
                  );
                },
              ),
              const SizedBox(height: 12),

              _buildActionCard(
                icon: Icons.volunteer_activism_rounded,
                title: 'Donate Your Points',
                subtitle: 'Support a good cause',
                onTap: () async {
                  print(
                      'HomeScreen - Navigating to donate with user: $_user and points: $_points');
                  // Await navigation
                  await Navigator.pushNamed(
                    context,
                    '/donate',
                    arguments: {'user': _user, 'points': _points},
                  );
                  // After returning, force reload the user data
                  print(
                      'HomeScreen - Returned from donate, refreshing points...');
                  _loadUserData(forceRefresh: true);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

