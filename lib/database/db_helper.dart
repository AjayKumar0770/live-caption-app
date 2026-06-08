import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class DatabaseHelper {
  static const String _dbName = 'livespeak.db';
  static const String tableSessions = 'sessions';
  static const String colId = 'id';
  static const String colTitle = 'title';
  static const String colText = 'text';
  static const String colCreatedAt = 'created_at';

  static Database? _database;

  static Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  static Future<Database> _initDatabase() async {
    final String path = join(await getDatabasesPath(), _dbName);
    return await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $tableSessions (
            $colId INTEGER PRIMARY KEY AUTOINCREMENT,
            $colTitle TEXT NOT NULL,
            $colText TEXT NOT NULL,
            $colCreatedAt TEXT NOT NULL
          )
        ''');
      },
    );
  }

  /// Insert a new transcription session.
  static Future<int> insertSession(String title, String text) async {
    final Database db = await database;
    return await db.insert(
      tableSessions,
      {
        colTitle: title,
        colText: text,
        colCreatedAt: DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Retrieve all sessions, ordered by creation date (newest first).
  static Future<List<Map<String, dynamic>>> getAllSessions() async {
    final Database db = await database;
    return await db.query(
      tableSessions,
      orderBy: '$colCreatedAt DESC',
    );
  }

  /// Delete a session by its ID.
  static Future<int> deleteSession(int id) async {
    final Database db = await database;
    return await db.delete(
      tableSessions,
      where: '$colId = ?',
      whereArgs: [id],
    );
  }
}
