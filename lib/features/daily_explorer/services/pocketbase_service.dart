import 'package:pocketbase/pocketbase.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import '../models/travel_activity.dart';
import '../models/travel_alert.dart';
import '../models/travel_memory.dart';

class PocketBaseService {
  /// PocketBase URL. Set `POCKETBASE_URL` in `.env`; on an Android emulator
  /// use `http://10.0.2.2:8090`, because `localhost` there is the emulator.
  static String get _baseUrl {
    final fromEnv = dotenv.isInitialized ? dotenv.maybeGet('POCKETBASE_URL') : null;
    if (fromEnv != null && fromEnv.trim().isNotEmpty) return fromEnv.trim();
    return kDebugMode ? 'http://localhost:8090' : 'https://your-production-url.com';
  }
  
  late final PocketBase _pb;
  
  // Collection names
  static const String activitiesCollection = 'travel_activities';
  static const String alertsCollection = 'travel_alerts';
  static const String memoriesCollection = 'travel_memories';
  static const String usersCollection = 'users';

  PocketBaseService() {
    _pb = PocketBase(_baseUrl);
  }

  PocketBase get client => _pb;

  // Authentication methods
  Future<bool> get isAuthenticated async {
    return _pb.authStore.isValid;
  }

  String? get currentUserId => _pb.authStore.model?.id;

  Future<void> signUp({
    required String email,
    required String password,
    required String name,
  }) async {
    try {
      await _pb.collection(usersCollection).create(body: {
        'email': email,
        'password': password,
        'passwordConfirm': password,
        'name': name,
      });
      
      // Auto sign in after successful registration
      await signIn(email: email, password: password);
    } catch (e) {
      throw Exception('Failed to sign up: $e');
    }
  }

  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    try {
      await _pb.collection(usersCollection).authWithPassword(email, password);
    } catch (e) {
      throw Exception('Failed to sign in: $e');
    }
  }

  Future<void> signOut() async {
    _pb.authStore.clear();
  }

  // Travel Activities CRUD

  /// Activities that overlap the given window. An activity that started
  /// before [startDate] but is still running, or one that ends after
  /// [endDate], is included (the old filter dropped both).
  Future<List<TravelActivity>> getActivities({
    DateTime? startDate,
    DateTime? endDate,
    ActivityStatus? status,
  }) async {
    try {
      final filters = <String>[];
      final params = <String, dynamic>{};

      if (currentUserId != null) {
        filters.add('userId = {:userId}');
        params['userId'] = currentUserId;
      }
      if (endDate != null) {
        filters.add('startTime < {:endDate}');
        params['endDate'] = endDate;
      }
      if (startDate != null) {
        filters.add('endTime > {:startDate}');
        params['startDate'] = startDate;
      }
      if (status != null) {
        filters.add('status = {:status}');
        params['status'] = status.name;
      }

      final records = await _pb.collection(activitiesCollection).getFullList(
        filter: _pb.filter(filters.join(' && '), params),
        sort: 'startTime',
      );

      return records
          .map((record) => TravelActivity.fromJson(record.toJson()))
          .toList();
    } catch (e) {
      throw Exception('Failed to get activities: $e');
    }
  }

  Future<TravelActivity> createActivity(TravelActivity activity) async {
    try {
      final data = activity.toJson()
        ..remove('id') // Let PocketBase generate the ID
        ..remove('created')
        ..remove('updated');
      data['userId'] = currentUserId;
      
      final record = await _pb.collection(activitiesCollection).create(body: data);
      return TravelActivity.fromJson(record.toJson());
    } catch (e) {
      throw Exception('Failed to create activity: $e');
    }
  }

  Future<TravelActivity> updateActivity(TravelActivity activity) async {
    try {
      final data = activity.toJson()
        // `created`/`updated` are managed by PocketBase itself.
        ..remove('id')
        ..remove('created')
        ..remove('updated');
      
      final record = await _pb.collection(activitiesCollection).update(
        activity.id,
        body: data,
      );
      return TravelActivity.fromJson(record.toJson());
    } catch (e) {
      throw Exception('Failed to update activity: $e');
    }
  }

  Future<void> deleteActivity(String activityId) async {
    try {
      await _pb.collection(activitiesCollection).delete(activityId);
    } catch (e) {
      throw Exception('Failed to delete activity: $e');
    }
  }

  // Travel Alerts CRUD
  Future<List<TravelAlert>> getAlerts({
    bool activeOnly = true,
  }) async {
    try {
      final filters = <String>[];
      final params = <String, dynamic>{};

      if (currentUserId != null) {
        filters.add('userId = {:userId}');
        params['userId'] = currentUserId;
      }

      if (activeOnly) {
        filters.add('isDismissed = false');
        filters.add('(expiresAt = "" || expiresAt > {:now})');
        params['now'] = DateTime.now();
      }

      final records = await _pb.collection(alertsCollection).getFullList(
        filter: _pb.filter(filters.join(' && '), params),
        sort: '-timestamp',
      );

      final alerts = records
          .map((record) => TravelAlert.fromJson(record.toJson()))
          .toList();
      // Priority is stored as text, so sorting on the server would order it
      // alphabetically (medium, low, high, critical). Sort by severity here.
      alerts.sort((a, b) {
        final byPriority = b.priority.index.compareTo(a.priority.index);
        return byPriority != 0 ? byPriority : b.timestamp.compareTo(a.timestamp);
      });
      return alerts;
    } catch (e) {
      throw Exception('Failed to get alerts: $e');
    }
  }

  Future<TravelAlert> createAlert(TravelAlert alert) async {
    try {
      final data = alert.toJson();
      data['userId'] = currentUserId;
      data.remove('id');
      
      final record = await _pb.collection(alertsCollection).create(body: data);
      return TravelAlert.fromJson(record.toJson());
    } catch (e) {
      throw Exception('Failed to create alert: $e');
    }
  }

  Future<TravelAlert> updateAlert(TravelAlert alert) async {
    try {
      final record = await _pb.collection(alertsCollection).update(
        alert.id,
        body: alert.toJson(),
      );
      return TravelAlert.fromJson(record.toJson());
    } catch (e) {
      throw Exception('Failed to update alert: $e');
    }
  }

  Future<void> dismissAlert(String alertId) async {
    try {
      await _pb.collection(alertsCollection).update(alertId, body: {
        'isDismissed': true,
      });
    } catch (e) {
      throw Exception('Failed to dismiss alert: $e');
    }
  }

  // Travel Memories CRUD
  Future<List<TravelMemory>> getMemories({
    String? activityId,
    DateTime? date,
  }) async {
    try {
      final filters = <String>[];
      
      if (currentUserId != null) {
        filters.add('userId = {:userId}');
      }
      
      final params = <String, dynamic>{};
      if (currentUserId != null) params['userId'] = currentUserId;

      if (activityId != null) {
        filters.add('activityId = {:activityId}');
        params['activityId'] = activityId;
      }

      if (date != null) {
        final startOfDay = DateTime(date.year, date.month, date.day);
        final endOfDay = startOfDay.add(const Duration(days: 1));
        filters.add('timestamp >= {:start} && timestamp < {:end}');
        params['start'] = startOfDay;
        params['end'] = endOfDay;
      }

      final records = await _pb.collection(memoriesCollection).getFullList(
        filter: _pb.filter(filters.join(' && '), params),
        sort: '-timestamp',
      );

      return records
          .map((record) => TravelMemory.fromJson(record.toJson()))
          .toList();
    } catch (e) {
      throw Exception('Failed to get memories: $e');
    }
  }

  Future<TravelMemory> createMemory(TravelMemory memory) async {
    try {
      final data = memory.toJson();
      data['userId'] = currentUserId;
      data.remove('id');
      
      final record = await _pb.collection(memoriesCollection).create(body: data);
      return TravelMemory.fromJson(record.toJson());
    } catch (e) {
      throw Exception('Failed to create memory: $e');
    }
  }

  Future<void> deleteMemory(String memoryId) async {
    try {
      await _pb.collection(memoriesCollection).delete(memoryId);
    } catch (e) {
      throw Exception('Failed to delete memory: $e');
    }
  }

  // File upload for photos and attachments
  Future<String> uploadFile(String filePath, String collection, String recordId) async {
    try {
      // TODO: Implement file upload when needed
      // This will require proper multipart file handling
      throw UnimplementedError('File upload not yet implemented');
    } catch (e) {
      throw Exception('Failed to upload file: $e');
    }
  }

  // Real-time subscriptions
  void subscribeToActivities(Function(TravelActivity) onUpdate) {
    _pb.collection(activitiesCollection).subscribe('*', (e) {
      if (e.record != null) {
        final activity = TravelActivity.fromJson(e.record!.toJson());
        onUpdate(activity);
      }
    });
  }

  void subscribeToAlerts(Function(TravelAlert) onAlert) {
    _pb.collection(alertsCollection).subscribe('*', (e) {
      if (e.record != null && e.action == 'create') {
        final alert = TravelAlert.fromJson(e.record!.toJson());
        onAlert(alert);
      }
    });
  }

  void unsubscribe() {
    _pb.collection(activitiesCollection).unsubscribe();
    _pb.collection(alertsCollection).unsubscribe();
  }
}