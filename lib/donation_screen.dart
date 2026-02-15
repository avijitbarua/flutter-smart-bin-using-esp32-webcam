import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'Database/database_helper.dart'; // Make sure this import path is correct

class DonationScreen extends StatefulWidget {
  const DonationScreen({super.key});

  @override
  State<DonationScreen> createState() => _DonationScreenState();
}

class _DonationScreenState extends State<DonationScreen> {
  int _currentPoints = 0;
  Map<String, dynamic>? _user;
  bool _isLoading = true;
  bool _isDonating = false;

  final _donationFormKey = GlobalKey<FormState>();
  final _donationAmountController = TextEditingController();

  // Mock list of foundations
  final List<Map<String, dynamic>> _foundations = [
    {
      'name': 'The ChildLife Foundation',
      'description': 'Providing critical care to children in need.',
      'icon': Icons.child_care_rounded,
      'color': Colors.blue,
    },
    {
      'name': 'Evergreen Elders Home',
      'description': 'Supporting and caring for the elderly.',
      'icon': Icons.elderly_rounded,
      'color': Colors.purple,
    },
    {
      'name': 'Ocean Cleanup Collective',
      'description': 'Removing plastic and waste from our oceans.',
      'icon': Icons.waves_rounded,
      'color': Colors.teal,
    },
    {
      'name': 'GreenWorld Reforestation',
      'description': 'Planting trees to combat climate change.',
      'icon': Icons.forest_rounded,
      'color': Colors.green[700],
    },
    {
      'name': 'Local Community Food Bank',
      'description': 'Fighting hunger in your local community.',
      'icon': Icons.food_bank_rounded,
      'color': Colors.orange,
    },
    {
      'name': 'Islamic Relief',
      'description': 'A leading Muslim charity fighting poverty worldwide.',
      'icon': Icons.volunteer_activism_rounded,
      'color': Colors.red[600],
    },
    {
      'name': 'Jaago Foundation',
      'description': 'Providing free education to underprivileged children in BD.',
      'icon': Icons.school_rounded,
      'color': const Color(0xFFF58220), // JAAGO's orange color
    },
    {
      'name': 'Bidyanondo Foundation',
      'description': 'Social welfare organization in Bangladesh run by volunteers.',
      'icon': Icons.groups_2_rounded,
      'color': const Color(0xFF007BFF),
    },
    {
      'name': 'BD Clean',
      'description': 'Aims to make Bangladesh a clean and hygienic country.',
      'icon': Icons.cleaning_services_rounded,
      'color': const Color(0xFF009688), // BD Clean's teal color
    },
    {
      'name': 'Badhan',
      'description': 'A voluntary blood donors\' organization in Bangladesh.',
      'icon': Icons.bloodtype_rounded,
      'color': const Color(0xFFE53935), // Red for blood
    },
    {
      'name': 'It\'s Humanity Foundation (IHF)',
      'description': 'Empowering underprivileged communities via education.',
      'icon': Icons.cast_for_education_rounded,
      'color': const Color(0xFFD81B60),
    },
    {
      'name': 'Sajida Foundation',
      'description': 'Health, financial services, and social development.',
      'icon': Icons.health_and_safety_rounded,
      'color': const Color(0xFF0288D1),
    },
    {
      'name': 'Mastul Foundation',
      'description': 'Provides shelter, education, and support to children.',
      'icon': Icons.roofing_rounded,
      'color': const Color(0xFFFFB300),
    },
  ];

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadInitialData();
  }

  @override
  void dispose() {
    _donationAmountController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final args =
    ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    if (args != null) {
      setState(() {
        _user = args['user'] as Map<String, dynamic>?;
        _currentPoints = args['points'] as int? ?? 0;
        _isLoading = false;
      });
    } else {
      // Fallback if data isn't passed correctly
      final userId = await DatabaseHelper.instance.getLoggedInUserId();
      if (userId != null) {
        final user = await DatabaseHelper.instance.getUserById(userId);
        final data = await DatabaseHelper.instance.getUserData(userId);
        if (mounted) {
          setState(() {
            _user = user;
            _currentPoints = data['points'] as int? ?? 0;
            _isLoading = false;
          });
        }
      }
    }
  }

  Future<void> _showDonationDialog(Map<String, dynamic> foundation) async {
    _donationAmountController.clear();
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true, // Allows sheet to resize with keyboard
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16.0)),
      ),
      builder: (ctx) {
        // Use StatefulBuilder to manage the bottom sheet's own state
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            return Padding(
              // Padding to account for keyboard
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                left: 24,
                right: 24,
                top: 24,
              ),
              child: Form(
                key: _donationFormKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Donate to ${foundation['name']}',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Your available points: $_currentPoints',
                      style: TextStyle(
                          fontSize: 16, color: Colors.grey[600]),
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: _donationAmountController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: 'Points to Donate',
                        prefixIcon: const Icon(Icons.eco_rounded),
                        filled: true,
                        fillColor: Colors.grey[100],
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12.0),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter an amount';
                        }
                        final amount = int.tryParse(value);
                        if (amount == null) {
                          return 'Invalid number';
                        }
                        if (amount <= 0) {
                          return 'Amount must be greater than 0';
                        }
                        if (amount > _currentPoints) {
                          return 'You don\'t have enough points';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: _isDonating
                          ? null
                          : () async {
                        if (_donationFormKey.currentState!.validate()) {
                          setModalState(() => _isDonating = true);
                          final amount =
                          int.parse(_donationAmountController.text);

                          // Call database
                          await DatabaseHelper.instance.addPoints(
                              _user!['id'] as int, -amount);

                          // Update local state
                          setState(() {
                            _currentPoints -= amount;
                          });

                          setModalState(() => _isDonating = false);
                          Navigator.pop(ctx, true); // Close sheet, return success
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 50),
                        backgroundColor: Colors.green,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12.0),
                        ),
                      ),
                      child: _isDonating
                          ? const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 3,
                        ),
                      )
                          : const Text(
                        'Confirm Donation',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    // Show success message if donation was made
    if (result == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Thank you for your donation to ${foundation['name']}!'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  Widget _buildFoundationCard(Map<String, dynamic> foundation) {
    return Card(
      elevation: 2.0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12.0),
      ),
      margin: const EdgeInsets.only(bottom: 12.0),
      child: InkWell(
        onTap: () => _showDonationDialog(foundation),
        borderRadius: BorderRadius.circular(12.0),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  color: (foundation['color'] as Color).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10.0),
                ),
                child: Icon(foundation['icon'] as IconData,
                    size: 28.0, color: foundation['color'] as Color),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      foundation['name'] as String,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      foundation['description'] as String,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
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
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text(
          'Donate Points',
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

              // --- 2. Foundations List ---
              Text(
                'Choose a Foundation',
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
                itemCount: _foundations.length,
                itemBuilder: (context, index) {
                  return _buildFoundationCard(_foundations[index]);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}