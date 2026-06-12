import '../models/models.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class ReputationLogic {
  /// Calculates the average rating a user received as a Barati (Guest).
  /// This is based on [hostRating] fields in applications.
  static double? calculateGuestRating(String userId, List<RoleApplication> allApplications) {
    final guestApps = allApplications
        .where((a) => a.applicantId == userId && a.hostRating != null)
        .toList();
    
    if (guestApps.isEmpty) return null;

    double total = 0;
    for (var app in guestApps) {
      total += app.hostRating!;
    }
    return total / guestApps.length;
  }

  /// Calculates the average rating a host received from their guests.
  /// This is based on [userRating] fields in applications to their events.
  static double? calculateHostRating(String hostId, List<RoleApplication> allApplications, List<BaratiEvent> allEvents) {
    final hostedEventIds = allEvents
        .where((e) => e.hostId == hostId)
        .map((e) => e.id)
        .toSet();
    
    final appsToHostedEvents = allApplications
        .where((a) => hostedEventIds.contains(a.eventId) && a.userRating != null)
        .toList();
    
    if (appsToHostedEvents.isEmpty) return null;

    double total = 0;
    for (var app in appsToHostedEvents) {
      total += app.userRating!;
    }
    return total / appsToHostedEvents.length;
  }

  /// Calculates the average rating for a specific event.
  static double? calculateEventRating(String eventId, List<RoleApplication> allApplications) {
    final eventApps = allApplications
        .where((a) => a.eventId == eventId && a.userRating != null)
        .toList();
    
    if (eventApps.isEmpty) return null;

    double total = 0;
    for (var app in eventApps) {
      total += app.userRating!;
    }
    return total / eventApps.length;
  }

  /// Counts the total number of events hosted by a user.
  static int countEventsHosted(String hostId, List<BaratiEvent> allEvents) {
    return allEvents.where((e) => e.hostId == hostId).length;
  }
}
class CacheLogic {
  static const String _CACHE_TIME_PREFIX = 'barati_ts_';
  static const int MAX_CACHE_AGE_HOURS = 48;
  static const int MAX_CACHE_ITEMS = 50;

  /// Strips large base64 strings from JSON data to avoid exceeding localStorage quota.
  static String getStrippedJson(dynamic data) {
    if (data is List) {
      return json.encode(data.map((item) => _stripItem(item)).toList());
    } else {
      return json.encode(_stripItem(data));
    }
  }

  static Map<String, dynamic> _stripItem(dynamic item) {
    // If item is a model, convert to Json first
    final Map<String, dynamic> map = Map<String, dynamic>.from(
      item is Map ? item : (item as dynamic).toJson()
    );
    
    // Remove base64 images (usually > 1000 chars) but keep URLs
    if (map.containsKey('profileImageUrl') && map['profileImageUrl'] != null) {
      if (map['profileImageUrl'].toString().length > 1000) {
        map['profileImageUrl'] = null; 
      }
    }
    if (map.containsKey('imageUrl') && map['imageUrl'] != null) {
      if (map['imageUrl'].toString().length > 1000) {
        map['imageUrl'] = null;
      }
    }
    return map;
  }

  /// Saves a timestamp for a cache key to track its age.
  static Future<void> markTimestamp(SharedPreferences prefs, String key) async {
    await prefs.setInt(_CACHE_TIME_PREFIX + key, DateTime.now().millisecondsSinceEpoch);
  }

  /// Performs a thorough cleanup of old or excessive cached data.
  static Future<void> performCleanup(SharedPreferences prefs) async {
    final keys = prefs.getKeys();
    final now = DateTime.now().millisecondsSinceEpoch;
    final maxAgeMs = MAX_CACHE_AGE_HOURS * 60 * 60 * 1000;

    // 1. Cleanup by Age
    final List<String> profileKeys = [];
    final List<String> eventKeys = [];

    for (final key in keys) {
      // Check if it's a timestamp key
      if (key.startsWith(_CACHE_TIME_PREFIX)) {
        final timestamp = prefs.getInt(key) ?? 0;
        if (now - timestamp > maxAgeMs) {
          final originalKey = key.replaceFirst(_CACHE_TIME_PREFIX, '');
          await prefs.remove(key);
          await prefs.remove(originalKey);
        }
      } 
      
      // Categorize for capacity cleanup
      if (key.startsWith('barati_full_profile_')) profileKeys.add(key);
      if (key.startsWith('barati_full_event_')) eventKeys.add(key);
    }

    // 2. Cleanup by Capacity (Keep only the most recent)
    if (profileKeys.length > MAX_CACHE_ITEMS) {
      profileKeys.sort((a, b) => (prefs.getInt(_CACHE_TIME_PREFIX + b) ?? 0).compareTo(prefs.getInt(_CACHE_TIME_PREFIX + a) ?? 0));
      for (int i = MAX_CACHE_ITEMS; i < profileKeys.length; i++) {
        await prefs.remove(profileKeys[i]);
        await prefs.remove(_CACHE_TIME_PREFIX + profileKeys[i]);
      }
    }

    if (eventKeys.length > MAX_CACHE_ITEMS) {
      eventKeys.sort((a, b) => (prefs.getInt(_CACHE_TIME_PREFIX + b) ?? 0).compareTo(prefs.getInt(_CACHE_TIME_PREFIX + a) ?? 0));
      for (int i = MAX_CACHE_ITEMS; i < eventKeys.length; i++) {
        await prefs.remove(eventKeys[i]);
        await prefs.remove(_CACHE_TIME_PREFIX + eventKeys[i]);
      }
    }
  }
}

class StringUtils {
  static String toTitleCase(String text) {
    if (text.isEmpty) return text;
    return text.split(' ').map((word) {
      if (word.isEmpty) return word;
      return word[0].toUpperCase() + word.substring(1).toLowerCase();
    }).join(' ');
  }
}
