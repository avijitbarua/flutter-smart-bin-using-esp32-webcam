import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:math'; // For generating random ticket codes

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._instance();
  static Database? _database;
  DatabaseHelper._instance();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final directory = await getApplicationDocumentsDirectory();
    final path = join(directory.path, 'smart_bin.db');
    print('Initializing database at: $path');
    return await openDatabase(
      path,
      version: 2, // <-- INCREMENTED VERSION
      onCreate: _onCreate,
      onUpgrade: _onUpgrade, // <-- ADDED ONUPGRADE
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    print('Creating tables: users, user_points, purchased_tickets');
    await db.execute('''
CREATE TABLE users (
id INTEGER PRIMARY KEY AUTOINCREMENT,
username TEXT UNIQUE,
password TEXT
)
''');
    await db.execute('''
CREATE TABLE user_points (
user_id INTEGER,
points INTEGER DEFAULT 0,
history TEXT,
FOREIGN KEY (user_id) REFERENCES users(id)
)
''');
    // --- NEW TABLE ---
    await db.execute('''
CREATE TABLE purchased_tickets (
id INTEGER PRIMARY KEY AUTOINCREMENT,
user_id INTEGER,
ticket_name TEXT,
ticket_type TEXT,
points_spent INTEGER,
purchase_date TEXT,
ticket_code TEXT UNIQUE,
FOREIGN KEY (user_id) REFERENCES users(id)
)
''');
  }

  // --- NEW: Handle database version upgrades ---
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      print('Upgrading database from v1 to v2... Adding purchased_tickets table.');
      await db.execute('''
CREATE TABLE purchased_tickets (
id INTEGER PRIMARY KEY AUTOINCREMENT,
user_id INTEGER,
ticket_name TEXT,
ticket_type TEXT,
points_spent INTEGER,
purchase_date TEXT,
ticket_code TEXT UNIQUE,
FOREIGN KEY (user_id) REFERENCES users(id)
)
''');
    }
  }

  // Save logged-in user ID to shared_preferences
  Future<void> saveLoggedInUserId(int userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('logged_in_user_id', userId);
    print('Saved logged-in user ID: $userId');
  }
// Delete a specific history entry
  Future<void> deleteHistoryEntry(int userId, int index) async {
    final db = await database;
    final currentData = await getUserData(userId);
    final history = jsonDecode(currentData['history'] as String) as List;
    if (index >= 0 && index < history.length) {
      final entry = history[index] as Map<String, dynamic>;
      final imagePath = entry['imagePath'] as String?;
      if (imagePath != null && File(imagePath).existsSync()) {
        await File(imagePath).delete();
        print('Deleted image: $imagePath');
      }
      history.removeAt(index);
      await db.update(
        'user_points',
        {'history': jsonEncode(history)},
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      print('Deleted history entry at index $index for user_id: $userId');
    }
  }
// Get logged-in user ID from shared_preferences
  Future<int?> getLoggedInUserId() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt('logged_in_user_id');
    print('Retrieved logged-in user ID: $userId');
    return userId;
  }

// Clear logged-in user ID on sign-out
  Future<void> clearLoggedInUserId() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('logged_in_user_id');
    print('Cleared logged-in user ID');
  }

// Get user by ID
  Future<Map<String, dynamic>?> getUserById(int userId) async {
    final db = await database;
    final result = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [userId],
    );
    if (result.isNotEmpty) {
      print('User retrieved by ID: $userId');
      return result.first;
    }
    print('No user found for ID: $userId');
    return null;
  }

// Save image to documents directory and return the file path
  Future<String> saveImage(Uint8List imageBytes, String timestamp) async {
    final directory = await getApplicationDocumentsDirectory();
    final imagesDir = Directory(join(directory.path, 'images'));
    if (!await imagesDir.exists()) {
      await imagesDir.create(recursive: true);
    }
    final filePath = join(imagesDir.path, '$timestamp.jpg');
    final file = File(filePath);
    await file.writeAsBytes(imageBytes, flush: true);
    print('Image saved to: $filePath');
    return filePath;
  }

// Sign up a new user
  Future<bool> signUp(String username, String password) async {
    final db = await database;
    final hashedPassword = _hashPassword(password);
    try {
      final userId = await db.insert(
        'users',
        {'username': username, 'password': hashedPassword},
        conflictAlgorithm: ConflictAlgorithm.fail,
      );
      print('User signed up: $username, id: $userId');
      await db.insert('user_points', {'user_id': userId, 'points': 0, 'history': jsonEncode([])});
      return true;
    } catch (e) {
      print('Sign-up error: $e');
      return false;
    }
  }

// Sign in a user
  Future<Map<String, dynamic>?> signIn(String username, String password) async {
    final db = await database;
    final hashedPassword = _hashPassword(password);
    final result = await db.query(
      'users',
      where: 'username = ? AND password = ?',
      whereArgs: [username, hashedPassword],
    );
    if (result.isNotEmpty) {
      final user = result.first;
      final userId = user['id'] as int;
      await saveLoggedInUserId(userId);
      print('User signed in: $username, id: $userId');
      return user;
    }
    print('Sign-in failed for username: $username');
    return null;
  }

// Get user data by ID
  Future<Map<String, dynamic>> getUserData(int userId) async {
    final db = await database;
    final result = await db.query(
      'user_points',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    if (result.isNotEmpty) {
      print('User data retrieved for user_id: $userId, points: ${result.first['points']}');
      return result.first;
    }
    print('No user data found for user_id: $userId');
    return {'points': 0, 'history': jsonEncode([])};
  }

// Update user points
  Future<void> addPoints(int userId, int points) async {
    final db = await database;
    final currentData = await getUserData(userId);
    final currentPoints = currentData['points'] as int? ?? 0;
    final newPoints = currentPoints + points;

    // Ensure points don't go below zero
    await db.update(
      'user_points',
      {'points': newPoints < 0 ? 0 : newPoints},
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    print('Added $points points for user_id: $userId, new total: ${newPoints < 0 ? 0 : newPoints}');
  }

// Add history entry
  Future<void> addHistoryEntry(int userId, int objectCount, int points, String imagePath) async {
    final db = await database;
    final currentData = await getUserData(userId);
    final history = jsonDecode(currentData['history'] as String) as List;
    history.add({
      'objectCount': objectCount,
      'points': points,
      'timestamp': DateTime.now().toIso8601String(),
      'imagePath': imagePath,
    });
    await db.update(
      'user_points',
      {'history': jsonEncode(history)},
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    print('Added history entry for user_id: $userId, imagePath: $imagePath');
  }

// Get history entries
  Future<List<Map<String, dynamic>>> getHistory(int userId) async {
    final db = await database;
    final result = await db.query(
      'user_points',
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    if (result.isNotEmpty) {
      final history = (jsonDecode(result.first['history'] as String) as List)
          .cast<Map<String, dynamic>>();
      print('Retrieved ${history.length} history entries for user_id: $userId');
      // Sort history by date, newest first, before returning
      history.sort((a, b) =>
          DateTime.parse(b['timestamp'] as String)
              .compareTo(DateTime.parse(a['timestamp'] as String)));
      return history;
    }
    print('No history found for user_id: $userId');
    return [];
  }

// Delete a specific history entry by timestamp (more robust)
  Future<void> deleteHistoryEntryByTimestamp(int userId, String timestamp) async {
    final db = await database;
    final currentData = await getUserData(userId);
    var history = (jsonDecode(currentData['history'] as String) as List)
        .cast<Map<String, dynamic>>();

    // Find the entry to delete
    Map<String, dynamic>? entryToDelete;
    history.removeWhere((entry) {
      if (entry['timestamp'] == timestamp) {
        entryToDelete = entry;
        return true;
      }
      return false;
    });

    if (entryToDelete != null) {
      final imagePath = entryToDelete!['imagePath'] as String?;
      if (imagePath != null && File(imagePath).existsSync()) {
        await File(imagePath).delete();
        print('Deleted image: $imagePath');
      }

      await db.update(
        'user_points',
        {'history': jsonEncode(history)},
        where: 'user_id = ?',
        whereArgs: [userId],
      );
      print('Deleted history entry with timestamp $timestamp for user_id: $userId');
    }
  }

// Clear all history for a user
  Future<void> clearHistory(int userId) async {
    final db = await database;
    final currentData = await getUserData(userId);
    final history = (jsonDecode(currentData['history'] as String) as List)
        .cast<Map<String, dynamic>>();

    for (var entry in history) {
      final imagePath = entry['imagePath'] as String?;
      if (imagePath != null && File(imagePath).existsSync()) {
        await File(imagePath).delete();
        print('Deleted image: $imagePath');
      }
    }
    await db.update(
      'user_points',
      {'history': jsonEncode([])},
      where: 'user_id = ?',
      whereArgs: [userId],
    );
    print('Cleared all history for user_id: $userId');
  }

  String _hashPassword(String password) {
    final bytes = utf8.encode(password);
    return sha256.convert(bytes).toString();
  }

  // --- NEW TICKET FUNCTIONS ---

  String _generateTicketCode() {
    // Generates a random 8-character alphanumeric code
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final rnd = Random();
    return String.fromCharCodes(Iterable.generate(
        8, (_) => chars.codeUnitAt(rnd.nextInt(chars.length))));
  }

  // Buy a ticket (transactional)
  Future<Map<String, dynamic>?> buyTicket(int userId, Map<String, dynamic> ticketData) async {
    final db = await database;
    final int price = ticketData['price'] as int;

    final currentData = await getUserData(userId);
    final currentPoints = currentData['points'] as int? ?? 0;

    if (currentPoints < price) {
      print('Ticket purchase failed: Not enough points');
      return null; // Not enough points
    }

    final newTicket = {
      'user_id': userId,
      'ticket_name': ticketData['name'] as String,
      'ticket_type': ticketData['type'] as String,
      'points_spent': price,
      'purchase_date': DateTime.now().toIso8601String(),
      'ticket_code': _generateTicketCode(),
    };

    try {
      await db.transaction((txn) async {
        // 1. Subtract points
        await txn.update(
          'user_points',
          {'points': currentPoints - price},
          where: 'user_id = ?',
          whereArgs: [userId],
        );

        // 2. Add ticket to purchased_tickets
        await txn.insert(
          'purchased_tickets',
          newTicket,
          conflictAlgorithm: ConflictAlgorithm.fail,
        );
      });

      print('Ticket purchased successfully: ${newTicket['ticket_name']}');
      // Return the ticket data we just inserted (the DB will add an 'id')
      final result = await db.query(
        'purchased_tickets',
        where: 'ticket_code = ?',
        whereArgs: [newTicket['ticket_code']],
      );
      return result.first;

    } catch (e) {
      print('Ticket purchase transaction failed: $e');
      return null;
    }
  }

  // Get all purchased tickets for a user
  Future<List<Map<String, dynamic>>> getPurchasedTickets(int userId) async {
    final db = await database;
    final result = await db.query(
      'purchased_tickets',
      where: 'user_id = ?',
      orderBy: 'purchase_date DESC', // Show newest tickets first
    );
    print('Retrieved ${result.length} purchased tickets for user_id: $userId');
    return result;
  }
}
