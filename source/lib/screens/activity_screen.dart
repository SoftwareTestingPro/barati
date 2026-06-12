import 'package:flutter/material.dart';
import '../widgets/barati_loader.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../models/models.dart';
import 'package:flutter/foundation.dart';
import '../services/supabase_service.dart';
import '../services/event_logic.dart';
import '../services/logic_service.dart';
import 'event_details_screen.dart';

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  // Global cache to allow background pre-loading from other screens
  static List<RoleApplication> cachedActivities = [];
  static Map<String, BaratiEvent> cachedEvents = {};
  static Map<String, BaratiUser> cachedProfiles = {};
  static DateTime? lastGlobalLoad;

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> with AutomaticKeepAliveClientMixin {
  bool _isLoading = true;
  String? _currentUserId;
  List<RoleApplication> _activities = ActivityScreen.cachedActivities;
  Map<String, BaratiUser> _profilesMap = ActivityScreen.cachedProfiles;
  Map<String, BaratiEvent> _eventsMap = ActivityScreen.cachedEvents;
  DateTime? _lastLoadTime = ActivityScreen.lastGlobalLoad;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadActivities();
  }

  Future<void> _loadActivities() async {
    // If we have cached data that is less than 5 minutes old, use it immediately
    if (ActivityScreen.lastGlobalLoad != null && 
        DateTime.now().difference(ActivityScreen.lastGlobalLoad!).inMinutes < 5 && 
        ActivityScreen.cachedActivities.isNotEmpty) {
      setState(() {
        _activities = ActivityScreen.cachedActivities;
        _eventsMap = ActivityScreen.cachedEvents;
        _profilesMap = ActivityScreen.cachedProfiles;
        _lastLoadTime = ActivityScreen.lastGlobalLoad;
        _isLoading = false;
      });
      return;
    }

    if (mounted) setState(() => _isLoading = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      _currentUserId = prefs.getString('barati_user_id') ?? prefs.getString('barati_mobileNumber');
      
      if (_currentUserId == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }

      // 1. Try to load from cache first for instant UI
      final cachedApps = prefs.getString('barati_cached_activity_apps');
      final cachedEvents = prefs.getString('barati_cached_activity_events');
      final cachedProfiles = prefs.getString('barati_cached_activity_profiles');

      if (cachedApps != null && cachedEvents != null && cachedProfiles != null) {
        try {
          final appsList = jsonDecode(cachedApps) as List;
          final eventsList = jsonDecode(cachedEvents) as List;
          final profilesList = jsonDecode(cachedProfiles) as List;

          final cApps = appsList.map((e) => RoleApplication.fromJson(e)).toList();
          final cEvents = eventsList.map((e) => BaratiEvent.fromJson(e)).toList();
          final cProfiles = profilesList.map((p) => BaratiUser.fromJson(p)).toList();

          if (mounted) {
            setState(() {
              _eventsMap = {for (var e in cEvents) e.id: e};
              _profilesMap = {for (var p in cProfiles) p.id: p};
              _activities = cApps;
              _lastLoadTime = DateTime.now();
              _isLoading = false;
            });
          }
        } catch (e) {
          debugPrint('Cache parse error: $e');
        }
      }

      // 2. Fetch fresh data
      try {
        final feed = await SupabaseService().getActivityFeed(_currentUserId!).timeout(const Duration(seconds: 15));

        final List<RoleApplication> freshApps = [];
        final Map<String, BaratiEvent> freshEventsMap = {};
        final Map<String, BaratiUser> freshProfilesMap = {};

        for (var item in feed) {
          try {
            // Parse Application
            final app = RoleApplication(
              id: item['id'],
              eventId: item['event_id'],
              applicantId: item['applicant_id'],
              appliedRole: (item['applied_role'] ?? 0) < FamilyRole.values.length ? FamilyRole.values[item['applied_role'] ?? 0] : FamilyRole.other,
              message: item['message'],
              isApproved: item['is_approved'],
              status: (item['status'] ?? 0) < ApplicationStatus.values.length ? ApplicationStatus.values[item['status'] ?? 0] : ApplicationStatus.pending,
              isInvitation: item['is_invitation'] ?? false,
              createdAt: item['created_at'] != null ? DateTime.parse(item['created_at']).toLocal() : null,
            );
            freshApps.add(app);

            // Parse Event
            final e = item['events'];
            if (e != null) {
              final event = BaratiEvent(
                id: e['id'] ?? '',
                hostId: e['host_id'] ?? '',
                title: e['title'] ?? 'Untitled Event',
                description: e['description'] ?? '',
                date: e['date'] != null ? DateTime.parse(e['date']).toLocal() : DateTime.now(),
                location: e['location'] ?? '',
                city: e['city'] ?? '',
                state: e['state'] ?? '',
                country: e['country'] ?? 'India',
                eventType: (e['event_type'] ?? 0) < EventType.values.length ? EventType.values[e['event_type'] ?? 0] : EventType.other,
                neededRoles: (e['needed_roles'] as List? ?? []).map((r) => EventRole.fromJson(r as Map<String, dynamic>)).toList(),
                approvedMemberIds: List<String>.from(e['approved_member_ids'] ?? []),
                imageUrl: e['image_url'] ?? '',
              );
              freshEventsMap[event.id] = event;

              // Parse Host Profile
              final h = e['host'];
              if (h != null) {
                final host = BaratiUser(
                  id: h['id'] ?? '',
                  name: h['name'] ?? 'Anonymous',
                  age: h['age'] ?? 25,
                  gender: h['gender'] ?? 'Other',
                  userRole: (h['user_role'] ?? 1) < UserRole.values.length ? UserRole.values[h['user_role'] ?? 1] : UserRole.baratiMember,
                  possibleRoles: (h['possible_roles'] as List? ?? []).map((r) => FamilyRole.values[r as int]).toList(),
                  bio: h['bio'] ?? '',
                  profileImageUrl: h['profile_image_url'],
                  city: h['city'] ?? '',
                  state: h['state'] ?? '',
                  profession: h['profession'] ?? '',
                  education: h['education'] ?? '',
                  languages: List<String>.from(h['languages'] ?? []),
                );
                freshProfilesMap[host.id] = host;
              }
            }

            // Parse Applicant Profile
            final a = item['applicant'];
            if (a != null) {
              final applicant = BaratiUser(
                id: a['id'] ?? '',
                name: a['name'] ?? 'Anonymous',
                age: a['age'] ?? 25,
                gender: a['gender'] ?? 'Other',
                userRole: (a['user_role'] ?? 1) < UserRole.values.length ? UserRole.values[a['user_role'] ?? 1] : UserRole.baratiMember,
                possibleRoles: (a['possible_roles'] as List? ?? []).map((r) => FamilyRole.values[r as int]).toList(),
                bio: a['bio'] ?? '',
                profileImageUrl: a['profile_image_url'],
                city: a['city'] ?? '',
                state: a['state'] ?? '',
                profession: a['profession'] ?? '',
                education: a['education'] ?? '',
                languages: List<String>.from(a['languages'] ?? []),
              );
              freshProfilesMap[applicant.id] = applicant;
            }
          } catch (e) {
            debugPrint('Error parsing activity item: $e');
          }
        }

        if (mounted) {
          setState(() {
            ActivityScreen.cachedActivities = freshApps;
            ActivityScreen.cachedEvents = freshEventsMap;
            ActivityScreen.cachedProfiles = freshProfilesMap;
            ActivityScreen.lastGlobalLoad = DateTime.now();

            _eventsMap = freshEventsMap;
            _profilesMap = freshProfilesMap;
            _activities = freshApps;
            _lastLoadTime = ActivityScreen.lastGlobalLoad;
            _isLoading = false;
          });
        }

        // 3. Update cache
        try {
          prefs.setString('barati_cached_activity_apps', CacheLogic.getStrippedJson(freshApps.take(50).toList()));
          prefs.setString('barati_cached_activity_events', CacheLogic.getStrippedJson(freshEventsMap.values.take(50).toList()));
          prefs.setString('barati_cached_activity_profiles', CacheLogic.getStrippedJson(freshProfilesMap.values.take(50).toList()));
        } catch (e) {
          debugPrint('Failed to update activity cache: $e');
        }
      } catch (e) {
        debugPrint('Fresh load error: $e');
        if (mounted) setState(() => _isLoading = false);
      }

    } catch (e) {
      debugPrint('Global load error: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _getActivityMessage(RoleApplication app, BaratiEvent event) {
    final applicant = _profilesMap[app.applicantId];
    final host = _profilesMap[event.hostId];
    
    final applicantName = applicant?.name.split(' ')[0] ?? 'Someone';
    final hostName = host?.name.split(' ')[0] ?? 'Someone';
    final eventTitle = event.title;
    
    String msg = '';

    if (app.applicantId == _currentUserId) {
      // I am the guest
      if (app.isInvitation) {
        if (app.status == ApplicationStatus.invitationPending) {
          msg = '$hostName requested you to join their event $eventTitle.';
        } else if (app.status == ApplicationStatus.invitationAccepted) {
          msg = 'You accepted $hostName\'s request to join their event $eventTitle.';
        } else if (app.status == ApplicationStatus.invitationDeclined) {
          msg = 'You declined $hostName\'s request to join their event $eventTitle.';
        }
      } else {
        if (app.status == ApplicationStatus.pending) {
          msg = 'You requested to join $hostName\'s event $eventTitle.';
        } else if (app.status == ApplicationStatus.approved) {
          msg = '$hostName approved your request to join their event $eventTitle.';
        } else if (app.status == ApplicationStatus.declined) {
          msg = '$hostName declined your request to join their event $eventTitle.';
        } else if (app.status == ApplicationStatus.withdrawn) {
          msg = 'You withdrew your request to join $hostName\'s event $eventTitle.';
        }
      }
    } else if (event.hostId == _currentUserId) {
      // I am the host
      if (app.isInvitation) {
        if (app.status == ApplicationStatus.invitationPending) {
          msg = 'You requested $applicantName to join your event $eventTitle.';
        } else if (app.status == ApplicationStatus.invitationAccepted) {
          msg = '$applicantName accepted your request to join your event $eventTitle.';
        } else if (app.status == ApplicationStatus.invitationDeclined) {
          msg = '$applicantName declined your request to join your event $eventTitle.';
        }
      } else {
        if (app.status == ApplicationStatus.pending) {
          msg = '$applicantName requested to join your event $eventTitle.';
        } else if (app.status == ApplicationStatus.approved) {
          msg = 'You approved $applicantName\'s request to join your event $eventTitle.';
        } else if (app.status == ApplicationStatus.declined) {
          msg = 'You declined $applicantName\'s request to join your event $eventTitle.';
        } else if (app.status == ApplicationStatus.withdrawn) {
          msg = '$applicantName withdrew their request to join your event $eventTitle.';
        }
      }
    }
    if (msg.isEmpty) msg = 'Activity on $eventTitle';
    return msg[0].toUpperCase() + msg.substring(1);
  }

  Widget _buildPageBackground() {
    return Container(
      decoration: const BoxDecoration(
        image: DecorationImage(
          image: AssetImage('assets/images/app_background.png'),
          fit: BoxFit.cover,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    
    // Group activities by date
    final grouped = _groupActivities(_activities);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text('Activity', style: GoogleFonts.playfairDisplay(fontWeight: FontWeight.bold, fontSize: 24)),
        centerTitle: false,
        backgroundColor: Colors.white.withOpacity(0.9),
        elevation: 0,
        automaticallyImplyLeading: false,
      ),
      body: Stack(
        children: [
          _buildPageBackground(),
          _isLoading && _activities.isEmpty
              ? ListView.builder(
                  padding: const EdgeInsets.only(top: 100, left: 16, right: 16),
                  itemCount: 8,
                  itemBuilder: (context, index) => _buildSkeletonActivityCard(),
                )
              : _activities.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.notifications_none, size: 64, color: Colors.grey[300]),
                          const SizedBox(height: 16),
                          Text(
                            'No activities yet.',
                            style: GoogleFonts.montserrat(color: Colors.grey, fontSize: 16),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(top: 100, left: 16, right: 16, bottom: 24),
                      itemCount: grouped.keys.length,
                      itemBuilder: (context, sectionIndex) {
                        final section = grouped.keys.elementAt(sectionIndex);
                        final sectionActivities = grouped[section]!;

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 8.0),
                              child: Text(
                                section,
                                style: GoogleFonts.montserrat(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ),
                            ...sectionActivities.map((app) => _buildActivityCard(app)).toList(),
                          ],
                        );
                      },
                    ),
        ],
      ),
    );
  }

  Map<String, List<RoleApplication>> _groupActivities(List<RoleApplication> apps) {
    final Map<String, List<RoleApplication>> groups = {};
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    for (var app in apps) {
      if (app.createdAt == null) continue;
      final date = DateTime(app.createdAt!.year, app.createdAt!.month, app.createdAt!.day);
      
      String label;
      if (date == today) {
        label = 'TODAY';
      } else if (date == yesterday) {
        label = 'YESTERDAY';
      } else {
        label = 'EARLIER';
      }

      groups.putIfAbsent(label, () => []).add(app);
    }
    return groups;
  }

  Widget _buildActivityCard(RoleApplication app) {
    final event = _eventsMap[app.eventId];
    if (event == null) return const SizedBox.shrink();

    final otherPerson = (app.applicantId == _currentUserId) ? _profilesMap[event.hostId] : _profilesMap[app.applicantId];
    final imageUrl = otherPerson?.profileImageUrl;
    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.9),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => EventDetailsScreen(event: event)),
            );
          },
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: theme.colorScheme.primary.withOpacity(0.2), width: 2),
                      ),
                      child: ClipOval(
                        child: imageUrl != null && imageUrl.startsWith('http')
                            ? Image.network(imageUrl, fit: BoxFit.cover)
                            : imageUrl != null
                                ? Image.memory(base64Decode(imageUrl), fit: BoxFit.cover)
                                : Container(
                                    color: theme.colorScheme.primary.withOpacity(0.1),
                                    child: Icon(Icons.person, color: theme.colorScheme.primary),
                                  ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: _getStatusColor(app.status),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: Icon(_getStatusIcon(app.status), size: 10, color: Colors.white),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _getActivityMessage(app, event),
                        style: GoogleFonts.montserrat(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              app.appliedRole.toLabel(),
                              style: GoogleFonts.montserrat(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                          if (app.createdAt != null)
                            Text(
                              _formatTimeAgo(app.createdAt!),
                              style: GoogleFonts.montserrat(
                                fontSize: 10,
                                color: Colors.grey[500],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.1, end: 0);
  }

  Color _getStatusColor(ApplicationStatus status) {
    switch (status) {
      case ApplicationStatus.approved:
      case ApplicationStatus.invitationAccepted:
        return Colors.green;
      case ApplicationStatus.declined:
      case ApplicationStatus.invitationDeclined:
        return Colors.red;
      case ApplicationStatus.pending:
      case ApplicationStatus.invitationPending:
        return Colors.amber;
      default:
        return Colors.grey;
    }
  }

  IconData _getStatusIcon(ApplicationStatus status) {
    switch (status) {
      case ApplicationStatus.approved:
      case ApplicationStatus.invitationAccepted:
        return Icons.check;
      case ApplicationStatus.declined:
      case ApplicationStatus.invitationDeclined:
        return Icons.close;
      case ApplicationStatus.pending:
      case ApplicationStatus.invitationPending:
        return Icons.access_time;
      default:
        return Icons.info_outline;
    }
  }

  String _formatTimeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
  Widget _buildSkeletonActivityCard() {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 16, left: 16, right: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(color: Colors.grey[100], shape: BoxShape.circle),
          ).animate(onPlay: (c) => c.repeat()).shimmer(duration: 1500.ms, color: theme.colorScheme.primary.withOpacity(0.1)),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 150,
                  height: 14,
                  decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(7)),
                ).animate(onPlay: (c) => c.repeat()).shimmer(duration: 1500.ms, delay: 200.ms, color: theme.colorScheme.primary.withOpacity(0.1)),
                const SizedBox(height: 8),
                Container(
                  width: 100,
                  height: 10,
                  decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(5)),
                ).animate(onPlay: (c) => c.repeat()).shimmer(duration: 1500.ms, delay: 400.ms, color: theme.colorScheme.primary.withOpacity(0.1)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
