import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StorageHelper {
  static const String _pointsKey = 'points';
  static const String _historyKey = 'history';

  // Add points to the total
  static Future<void> addPoints(int points) async {
    final prefs = await SharedPreferences.getInstance();
    int currentPoints = prefs.getInt(_pointsKey) ?? 0;
    await prefs.setInt(_pointsKey, currentPoints + points);
  }

  // Get total points
  static Future<int> getPoints() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_pointsKey) ?? 0;
  }

  // Save image to documents directory and return the file path
  static Future<String> saveImage(Uint8List imageBytes, String timestamp) async {
    final directory = await getApplicationDocumentsDirectory();
    final filePath = '${directory.path}/history_image_$timestamp.jpg';
    final file = File(filePath);
    await file.writeAsBytes(imageBytes, flush: true);
    return filePath;
  }
  static Future<void> deductPoints(int points) async {
    final prefs = await SharedPreferences.getInstance();
    int current = await getPoints();
    await prefs.setInt(_pointsKey, current - points);
  }
  // Add history entry with object count, points, timestamp, and image path
  static Future<void> addHistoryEntry(int objectCount, int points, String imagePath) async {
    final prefs = await SharedPreferences.getInstance();
    List<String> history = prefs.getStringList(_historyKey) ?? [];
    final entry = {
      'objectCount': objectCount,
      'points': points,
      'timestamp': DateTime.now().toIso8601String(),
      'imagePath': imagePath,
    };
    history.add(jsonEncode(entry));
    await prefs.setStringList(_historyKey, history);
  }

  // Get history entries
  static Future<List<Map<String, dynamic>>> getHistory() async {
    final prefs = await SharedPreferences.getInstance();
    List<String> history = prefs.getStringList(_historyKey) ?? [];
    return history.map((entry) => jsonDecode(entry) as Map<String, dynamic>).toList();
  }

  // Delete a specific history entry by index and its associated image
  static Future<void> deleteHistoryEntry(int index) async {
    final prefs = await SharedPreferences.getInstance();
    List<String> history = prefs.getStringList(_historyKey) ?? [];
    if (index >= 0 && index < history.length) {
      final entry = jsonDecode(history[index]) as Map<String, dynamic>;
      final imagePath = entry['imagePath'] as String?;
      if (imagePath != null && File(imagePath).existsSync()) {
        await File(imagePath).delete();
      }
      history.removeAt(index);
      await prefs.setStringList(_historyKey, history);
    }
  }

  // Clear all history
  static Future<void> clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    List<String> history = prefs.getStringList(_historyKey) ?? [];
    for (String entry in history) {
      final entryMap = jsonDecode(entry) as Map<String, dynamic>;
      final imagePath = entryMap['imagePath'] as String?;
      if (imagePath != null && File(imagePath).existsSync()) {
        await File(imagePath).delete();
      }
    }
    await prefs.remove(_historyKey);
  }
}