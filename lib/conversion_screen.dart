import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'Database/database_helper.dart'; // Make sure this import path is correct

class ConversionScreen extends StatefulWidget {
  const ConversionScreen({super.key});

  @override
  State<ConversionScreen> createState() => _ConversionScreenState();
}

class _ConversionScreenState extends State<ConversionScreen> {
  int _currentPoints = 0;
  Map<String, dynamic>? _user;
  bool _isLoading = true;
  bool _isRedeeming = false;

  // --- List of Reward Options ---
  final List<Map<String, dynamic>> _rewardOptions = [
    {
      'name': 'Mobile Recharge ৳20',
      'description': '৳20 recharge for any operator.',
      'icon': Icons.phone_android_rounded,
      'color': Colors.blue[700],
      'price': 250,
    },
    {
      'name': 'Shopping Voucher ৳50',
      'description': 'Get ৳50 off at partner stores.',
      'icon': Icons.shopping_bag_rounded,
      'color': Colors.purple[600],
      'price': 500,
    },
    {
      'name': 'Plant a Tree',
      'description': 'Fund the planting of one tree.',
      'icon': Icons.forest_rounded,
      'color': Colors.green[700],
      'price': 100,
    },
    {
      'name': 'Mobile Recharge ৳50',
      'description': '৳50 recharge for any operator.',
      'icon': Icons.phone_android_rounded,
      'color': Colors.blue[800],
      'price': 550,
    },
    {
      'name': 'Shopping Voucher ৳100',
      'description': 'Get ৳100 off at partner stores.',
      'icon': Icons.shopping_bag_rounded,
      'color': Colors.purple[700],
      'price': 1000,
    },
    {
      'name': 'Food Delivery Voucher ৳100',
      'description': 'Get ৳100 off on your next order.',
      'icon': Icons.delivery_dining_rounded,
      'color': Colors.red[600],
      'price': 1200,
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
    Map<String, dynamic>? user;
    int points = 0;

    if (args != null) {
      user = args['user'] as Map<String, dynamic>?;
    }

    // Always load fresh user data, as 'user' from args might be stale
    // but we can use it as a fallback
    final userId = await DatabaseHelper.instance.getLoggedInUserId();
    if (userId != null) {
      final dbUser = await DatabaseHelper.instance.getUserById(userId);
      if (dbUser != null) {
        user = dbUser; // Use freshest data
      }
      final data = await DatabaseHelper.instance.getUserData(userId);
      points = data['points'] as int? ?? 0;
    } else if (user != null) {
      // Fallback for points if user was passed but no ID in sharedprefs
      final data = await DatabaseHelper.instance.getUserData(user['id'] as int);
      points = data['points'] as int? ?? 0;
    }


    if (mounted) {
      setState(() {
        _user = user;
        _currentPoints = points;
        _isLoading = false;
      });
    }
  }

  // --- Show confirmation before redeeming ---
  Future<void> _showRedeemDialog(Map<String, dynamic> reward) async {
    final int price = reward['price'] as int;

    if (_currentPoints < price) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You do not have enough points for this reward.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final result = await showModalBottomSheet<bool>(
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
                    'Confirm Redemption',
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Redeem ${reward['name']}?',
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
                    onPressed: _isRedeeming
                        ? null
                        : () async {
                      setModalState(() => _isRedeeming = true);

                      // Call database to subtract points
                      await DatabaseHelper.instance
                          .addPoints(_user!['id'] as int, -price);

                      // Update local state
                      setState(() {
                        _currentPoints -= price;
                      });

                      setModalState(() => _isRedeeming = false);
                      Navigator.pop(ctx, true); // Close sheet, return success
                    },
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                      backgroundColor: Colors.green,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12.0),
                      ),
                    ),
                    child: _isRedeeming
                        ? const SizedBox(
                      height: 24,
                      width: 24,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 3,
                      ),
                    )
                        : const Text(
                      'Confirm & Redeem',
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

    // Show success message if redeemed
    if (result == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Successfully redeemed ${reward['name']}!'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  // --- Helper to build the reward cards ---
  Widget _buildRewardCard(Map<String, dynamic> reward) {
    final int price = reward['price'] as int;

    return Card(
      elevation: 2.0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.0),
      ),
      margin: const EdgeInsets.only(bottom: 12.0),
      child: InkWell(
        onTap: () => _showRedeemDialog(reward),
        borderRadius: BorderRadius.circular(12.0),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  color: (reward['color'] as Color).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10.0),
                ),
                child: Icon(reward['icon'] as IconData,
                    size: 28.0, color: reward['color'] as Color),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reward['name'] as String,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      reward['description'] as String,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Price chip
              Chip(
                label: Text(
                  '$price Pts',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.green[800],
                  ),
                ),
                backgroundColor: Colors.green.withOpacity(0.1),
                avatar: Icon(Icons.eco_rounded, color: Colors.green[800], size: 16),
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
          'Convert Points',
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

              // --- 2. Rewards List ---
              Text(
                'Redeem for Rewards',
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
                itemCount: _rewardOptions.length,
                itemBuilder: (context, index) {
                  return _buildRewardCard(_rewardOptions[index]);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
