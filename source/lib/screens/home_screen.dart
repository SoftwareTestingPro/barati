import 'package:flutter/material.dart';
import '../widgets/barati_loader.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:marquee/marquee.dart';
import 'dart:ui' as ui;
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:intl/intl.dart';
import '../models/models.dart';
import 'profile_screen.dart';
import 'add_event_screen.dart';
import 'event_details_screen.dart';
import 'manage_applications_screen.dart';
import 'public_profile_screen.dart';
import 'activity_screen.dart';
import '../services/supabase_service.dart';
import '../services/logic_service.dart';
import '../services/event_logic.dart';
import 'package:flutter_animate/flutter_animate.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  UserRole _currentType = UserRole.host;
  List<BaratiEvent> _events = [];
  List<BaratiEvent> _filteredEvents = [];
  List<BaratiUser> _profiles = [];
  List<BaratiUser> _filteredProfiles = [];
  List<FamilyRole> _userRoles = [];
  List<RoleApplication> _userApplications = [];
  List<RoleApplication> _allApplications = [];
  int _eventsHostedCount = 0;
  bool _isLoading = true;
  String _firstName = 'User';
  String? _profileImageUrl;
  String? _currentUserId;
  String? _userGender;
  final _searchController = TextEditingController();
  int _unreadActivityCount = 0;
  DateTime? _lastEssentialLoad;
  
  // Event Filters
  String? _filterCountry;
  String? _filterState;
  String? _filterCity;
  FamilyRole? _filterRole;
  bool _filterOnlyMatchesMyRoles = false;

  @override
  void initState() {
    super.initState();
    _checkProfile();
    _loadData();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      _filteredProfiles = _profiles.where((p) {
        final matchesName = p.name.toLowerCase().contains(query);
        final matchesRole = p.possibleRoles.any((r) => 
          r.isValidForGender(p.gender) && r.toLabel().toLowerCase().contains(query)
        );
        return matchesName || matchesRole;
      }).toList();
    });
  }

  bool _isDiscoveryLoaded = false;

  Future<void> _checkProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final mobileNumber = prefs.getString('barati_mobileNumber');
    
    if (mobileNumber != null) {
      final profile = await SupabaseService().getProfile(mobileNumber);
      if (profile == null) {
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const ProfileScreen()),
        );
      } else {
        await prefs.setString('barati_userName', profile.name);
        await prefs.setBool('barati_hasProfile', true);
        if (mounted) {
          setState(() {
            _firstName = profile.name.split(' ')[0];
            _userRoles = profile.possibleRoles;
            _profileImageUrl = profile.profileImageUrl;
          });
        }
      }
    }
  }

  Future<void> _loadData() async {
    // 1. Instant UI: Load what we can from local cache immediately
    await _loadFromCache();
    
    // 2. Background: Refresh from cloud
    await _loadEssentialData();
  }

  Future<void> _loadFromCache() async {
    final prefs = await SharedPreferences.getInstance();
    _currentUserId = prefs.getString('barati_user_id') ?? prefs.getString('barati_mobileNumber') ?? 'anonymous';
    final currentUserId = _currentUserId!;

    final cachedProfilesJson = prefs.getString('barati_cached_home_profiles');
    final cachedEventsJson = prefs.getString('barati_cached_home_events');

    if (cachedProfilesJson != null || cachedEventsJson != null) {
      if (mounted) {
        setState(() {
          if (cachedProfilesJson != null) {
            try {
              final List<dynamic> decoded = json.decode(cachedProfilesJson);
              _profiles = decoded.map((p) => BaratiUser.fromJson(p)).toList();
              _filteredProfiles = _profiles;
            } catch (e) {
              debugPrint('Cache parsing error (profiles): $e');
            }
          }
          if (cachedEventsJson != null) {
            try {
              final List<dynamic> decoded = json.decode(cachedEventsJson);
              _events = decoded.map((e) => BaratiEvent.fromJson(e)).toList();
            } catch (e) {
              debugPrint('Cache parsing error (events): $e');
            }
          }
          _isDiscoveryLoaded = true;
          _applyInitialFiltering(currentUserId);
        });
      }
    }
  }

  Future<void> _loadEssentialData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    
    final prefs = await SharedPreferences.getInstance();
    _currentUserId = prefs.getString('barati_user_id') ?? prefs.getString('barati_mobileNumber') ?? 'anonymous';
    final currentUserId = _currentUserId!;

    try {
      // 1. Fetch only Essential User & Host Info (Parallel)
      final results = await Future.wait([
        SupabaseService().getEventsByHost(currentUserId),
        SupabaseService().getEventsParticipated(currentUserId),
        SupabaseService().getApplicationsForUser(currentUserId),
        SupabaseService().getApplicationsByHost(currentUserId),
      ]);

      final hostedEvents = results[0] as List<BaratiEvent>;
      final participatedEvents = results[1] as List<BaratiEvent>;
      final userApps = results[2] as List<RoleApplication>;
      final appsByMeAsHost = results[3] as List<RoleApplication>;

      if (mounted) {
        setState(() {
          // Merge personal events into existing events list to avoid nuking discovery data
          final Map<String, BaratiEvent> eventMap = {for (var e in _events) e.id: e};
          for (var e in hostedEvents) eventMap[e.id] = e;
          for (var e in participatedEvents) eventMap[e.id] = e;
          
          _events = eventMap.values.toList();
          _userApplications = userApps;
          _allApplications = [...userApps, ...appsByMeAsHost];
          
          _applyInitialFiltering(currentUserId);
          
          final activityCount = _allApplications.length;
          final lastViewed = prefs.getInt('barati_lastViewedActivityCount') ?? 0;
          _unreadActivityCount = activityCount > lastViewed ? activityCount - lastViewed : 0;
          
          _lastEssentialLoad = DateTime.now();
          _isLoading = false;
        });
      }

      // SILENT BACKGROUND PRE-LOAD:
      // Start fetching activity feed in the background immediately after personal data is ready.
      // This populates the ActivityScreen.cachedActivities so the tab is instant.
      if (mounted) {
        // We create a temporary instance just to trigger the background load
        // Actually, better to just call a static helper if we had one, but 
        // since we use a stateful widget, we'll just let the IndexedStack 
        // handle the first one, OR we can explicitly call the service here.
        SupabaseService().getActivityFeed(currentUserId).then((data) {
           // We don't need to do anything with the data here, 
           // but we could populate the cache if we wanted to be double sure.
           // However, since IndexedStack builds ActivityScreen immediately, 
           // its initState is already running.
        });
      }
      if (mounted) {
        try {
          prefs.setString('barati_cached_home_events', CacheLogic.getStrippedJson(_events.take(20).toList()));
        } catch (e) {
          debugPrint('Failed to update essential cache: $e');
        }
      }

      // Kick off discovery loading in the background so profiles/events are ready when needed
      // but DON'T await it here so the Host dashboard shows up instantly.
      _loadDiscoveryData();

    } catch (e) {
      debugPrint('Error loading essential data: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  bool _isDiscoveryLoading = false;
  Future<void> _loadDiscoveryData() async {
    if (_isDiscoveryLoaded || _isDiscoveryLoading || !mounted) return;
    
    setState(() => _isDiscoveryLoading = true);
    
    try {
      final prefs = await SharedPreferences.getInstance();
      final results = await Future.wait([
        SupabaseService().getEventsLight(), // Global future events (Faster)
        SupabaseService().getProfilesLight(), // Global available members (Faster)
      ]);

      final cloudEvents = results[0] as List<BaratiEvent>;
      final cloudProfiles = results[1] as List<BaratiUser>;

      if (mounted) {
        setState(() {
          // Merge discovery events with personal events, avoiding duplicates
          final Map<String, BaratiEvent> eventMap = {for (var e in _events) e.id: e};
          for (var e in cloudEvents) {
            eventMap[e.id] = e;
          }
          _events = eventMap.values.toList();
          
          _profiles = cloudProfiles.where((p) => p.id != _currentUserId).toList();
          _filteredProfiles = _profiles;
          _isDiscoveryLoaded = true;
          _isDiscoveryLoading = false;
          _applyInitialFiltering(_currentUserId!);
        });
      }
      if (mounted) {
        try {
          prefs.setString('barati_cached_home_profiles', CacheLogic.getStrippedJson(_profiles.take(20).toList()));
          prefs.setString('barati_cached_home_events', CacheLogic.getStrippedJson(_events.take(50).toList()));
        } catch (e) {
          debugPrint('Failed to update discovery cache: $e');
        }
      }
    } catch (e) {
      debugPrint('Error loading discovery data: $e');
      if (mounted) setState(() => _isDiscoveryLoading = false);
    }
  }

  void _applyInitialFiltering(String currentUserId) {
    if (_currentType == UserRole.host) {
      _filteredEvents = _events.where((e) => e.hostId == currentUserId).toList();
    } else {
      _filteredEvents = _events.where((event) {
        final isNotMe = event.hostId != currentUserId;
        if (!isNotMe) return false;

        // Apply filters
        if (_filterCountry != null && _filterCountry!.isNotEmpty && event.country != _filterCountry) return false;
        if (_filterState != null && _filterState!.isNotEmpty && event.state != _filterState) return false;
        if (_filterCity != null && _filterCity!.isNotEmpty && event.city != _filterCity) return false;
        
        if (_filterRole != null) {
          final hasRole = event.neededRoles.any((r) => r.role == _filterRole);
          if (!hasRole) return false;
        }

        if (_filterOnlyMatchesMyRoles) {
          final matchesAny = event.neededRoles.any((r) => 
            _userRoles.contains(r.role) && 
            EventRole.matchGender(_userGender ?? 'Other', r.gender)
          );
          if (!matchesAny) return false;
        }

        return true;
      }).toList();
    }
  }

  Future<void> _loadEvents() async {
    // Reset discovery flag to allow a fresh fetch
    _isDiscoveryLoaded = false;
    
    // Always refresh essential personal data
    await _loadEssentialData();
    
    // If we are currently in discovery mode, also refresh discovery data
    if (_currentType == UserRole.baratiMember) {
      await _loadDiscoveryData();
    }
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0),
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          hintText: 'Search for roles or people...',
          prefixIcon: const Icon(Icons.search, size: 20),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
      ),
    );
  }

  Widget _buildAvailableBaratiList() {
    final theme = Theme.of(context);
    if (_isDiscoveryLoading || (_profiles.isEmpty && !_isDiscoveryLoaded)) {
      return SizedBox(
        height: 190,
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          scrollDirection: Axis.horizontal,
          itemCount: 3,
          itemBuilder: (context, index) => _buildSkeletonProfileCard(),
        ),
      );
    }
    
    if (_filteredProfiles.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            children: [
              Icon(Icons.search_off, color: Colors.grey[300], size: 40),
              const SizedBox(height: 8),
              Text('No matching family members found.', style: GoogleFonts.montserrat(color: Colors.grey[500], fontSize: 12)),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      height: 240,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        scrollDirection: Axis.horizontal,
        itemCount: _filteredProfiles.length,
        itemBuilder: (context, index) {
          final profile = _filteredProfiles[index];
          final location = [
            profile.state,
            profile.country
          ].where((s) => s.isNotEmpty).join(', ');

          return GestureDetector(
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => PublicProfileScreen(user: profile),
                ),
              );
            },
            child: Container(
              width: 180,
              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Color.alphaBlend(theme.colorScheme.primary.withOpacity(0.08), Colors.white),
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.06),
                    blurRadius: 20,
                    spreadRadius: 0,
                    offset: const Offset(0, 10),
                  ),
                ],
                border: Border.all(color: theme.colorScheme.primary.withOpacity(0.15), width: 1.2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Portrait Image
                  Expanded(
                    flex: 7,
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                        color: theme.colorScheme.primary.withOpacity(0.05),
                      ),
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                        child: profile.profileImageUrl != null
                          ? profile.profileImageUrl!.startsWith('http')
                            ? Image.network(profile.profileImageUrl!, fit: BoxFit.cover, width: double.infinity)
                            : Image.memory(base64Decode(profile.profileImageUrl!), fit: BoxFit.cover, width: double.infinity)
                          : Center(child: Icon(Icons.person, size: 50, color: theme.colorScheme.primary.withOpacity(0.2))),
                      ),
                    ),
                  ),
                  // Info Area
                  Expanded(
                    flex: 3,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12.0, 10.0, 12.0, 8.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                           _buildMarqueeText(
                            text: StringUtils.toTitleCase(profile.name),
                            style: GoogleFonts.montserrat(
                              fontWeight: FontWeight.bold, 
                              fontSize: 13, 
                              color: Colors.black87
                            ),
                            height: 18,
                            maxWidth: 160,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 2),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.location_on, size: 10, color: theme.colorScheme.primary),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  location,
                                  style: GoogleFonts.montserrat(
                                    fontSize: 10, 
                                    color: Colors.grey[600], 
                                    fontWeight: FontWeight.w500,
                                    height: 1.1
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          ),
                          _buildUserRating(profile.id),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSkeletonProfileCard() {
    final theme = Theme.of(context);
    return Container(
      width: 180,
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.grey[100]!),
      ),
      child: Column(
        children: [
          Expanded(
            flex: 7,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.grey[50],
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
            ).animate(onPlay: (c) => c.repeat()).shimmer(duration: 1500.ms),
          ),
          Expanded(
            flex: 3,
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 100,
                    height: 12,
                    decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(4)),
                  ).animate(onPlay: (c) => c.repeat()).shimmer(duration: 1500.ms),
                  const SizedBox(height: 6),
                  Container(
                    width: 80,
                    height: 10,
                    decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(4)),
                  ).animate(onPlay: (c) => c.repeat()).shimmer(duration: 1500.ms),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMarqueeText({
    required String text,
    required TextStyle style,
    required double height,
    required double maxWidth,
    double blankSpace = 20.0,
    double velocity = 30.0,
    TextAlign textAlign = TextAlign.start,
  }) {
    final textPainter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: 1,
      textDirection: ui.TextDirection.ltr,
    )..layout();

    if (textPainter.width <= maxWidth) {
      return SizedBox(
        height: height,
        child: Text(
          text,
          style: style,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: textAlign,
        ),
      );
    }

    return SizedBox(
      height: height,
      child: Marquee(
        text: text,
        style: style,
        scrollAxis: Axis.horizontal,
        crossAxisAlignment: CrossAxisAlignment.start,
        blankSpace: blankSpace,
        velocity: velocity,
        pauseAfterRound: const Duration(seconds: 2),
        accelerationDuration: const Duration(seconds: 1),
        accelerationCurve: Curves.linear,
        decelerationDuration: const Duration(milliseconds: 500),
        decelerationCurve: Curves.easeOut,
      ),
    );
  }

  Widget _buildUserRating(String userId) {
    final avg = ReputationLogic.calculateGuestRating(userId, _allApplications);
    
    if (avg == null) return const SizedBox.shrink();

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.star, size: 12, color: Colors.amber),
        const SizedBox(width: 2),
        Text(
          avg.toStringAsFixed(1),
          style: GoogleFonts.montserrat(fontSize: 10, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Widget _buildDecorativeShape(double size, Color color, {bool isCircle = true}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isCircle ? null : BorderRadius.circular(size * 0.2),
      ),
    );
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
    final theme = Theme.of(context);
    
    // We removed the global _isLoading block to allow the background and 
    // skeleton cards to render immediately for a more premium experience.

    Widget _buildMainContent() {
      return Stack(
        children: [
          _buildPageBackground(),
          RefreshIndicator(
            onRefresh: _loadEvents,
            color: Theme.of(context).colorScheme.primary,
            child: CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: _buildTopBar(context),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 24.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_currentType == UserRole.host) ...[
                          _buildHostDashboard(),
                        ] else ...[
                          _buildSectionHeader(
                            context, 
                            'Find Your Family',
                            suffix: Text(
                              '${_filteredProfiles.length} People',
                              style: GoogleFonts.montserrat(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.primary.withOpacity(0.8),
                              ),
                            ),
                          ),
                          _buildSearchBar(),
                          const SizedBox(height: 8),
                          _buildAvailableBaratiList(),
                          const SizedBox(height: 16),
                          _buildSectionHeader(
                            context, 
                            'Upcoming Wedding Events',
                            suffix: IconButton(
                              icon: Icon(
                                Icons.filter_list, 
                                color: (_filterCountry != null || _filterState != null || _filterCity != null || _filterRole != null || _filterOnlyMatchesMyRoles)
                                  ? theme.colorScheme.primary
                                  : Colors.grey,
                              ),
                              onPressed: _showEventFilterSheet,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _buildWeddingEventsList(isPast: false),
                          
                          // Past Events in Discovery
                          Builder(
                            builder: (context) {
                              final pastDisc = _filteredEvents.where((e) => e.date.isBefore(DateTime.now())).toList();
                              if (pastDisc.isEmpty) return const SizedBox.shrink();
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 24),
                                  _buildSectionHeader(context, 'Memories of Past Events'),
                                  const SizedBox(height: 8),
                                  _buildWeddingEventsList(isPast: true),
                                ],
                              );
                            },
                          ),

                          const SizedBox(height: 16),
                          if (_userApplications.any((app) {
                            final event = _events.firstWhere((e) => e.id == app.eventId, orElse: () => BaratiEvent(id: 'dummy', hostId: '', title: '', description: '', date: DateTime.now(), location: '', eventType: EventType.other, neededRoles: [], imageUrl: '', city: '', state: '', country: 'India'));
                            return event.id != 'dummy' && event.date.isAfter(DateTime.now()) && app.isApproved;
                          })) ...[
                            _buildSectionHeader(context, 'Confirmed Participations'),
                            const SizedBox(height: 8),
                            _buildApprovedEventsList(),
                            const SizedBox(height: 8),
                          ],
                          if (_userApplications.any((app) {
                            final event = _events.firstWhere((e) => e.id == app.eventId, orElse: () => BaratiEvent(id: 'dummy', hostId: '', title: '', description: '', date: DateTime.now(), location: '', eventType: EventType.other, neededRoles: [], imageUrl: '', city: '', state: '', country: 'India'));
                            return event.id != 'dummy' && event.date.isBefore(DateTime.now()) && app.isApproved;
                          })) ...[
                            const SizedBox(height: 8),
                            _buildSectionHeader(context, 'My Wedding History'),
                            const SizedBox(height: 8),
                            _buildMyApplicationsList(isPast: true),
                          ],
                        ],
                        const SizedBox(height: 20),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          _buildMainContent(), // Index 0: Host
          _buildMainContent(), // Index 1: Discover (Shared content with role toggle logic)
          AddEventScreen(
            onSaveComplete: () {
              _loadData();
              setState(() => _selectedIndex = 0);
            },
          ), // Index 2: Create
          const ActivityScreen(), // Index 3: Activity (Now persistent)
          const ProfileScreen(isEditMode: true), // Index 4: Profile
        ],
      ),
      bottomNavigationBar: _buildBottomNav(theme),
    );
  }

  Widget _buildRoleToggle(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(30),
          boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 10)],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildToggleButton('Host', UserRole.host),
            _buildToggleButton('Be a Barati', UserRole.baratiMember),
          ],
        ),
      ),
    );
  }

  Widget _buildToggleButton(String label, UserRole type) {
    bool isSelected = _currentType == type;
    return GestureDetector(
      onTap: () async {
        final prefs = await SharedPreferences.getInstance();
        final userId = prefs.getString('barati_user_id') ?? prefs.getString('barati_mobileNumber') ?? 'anonymous';
        
        setState(() {
          _currentType = type;
          if (_currentType == UserRole.host) {
            _filteredEvents = _events.where((e) => e.hostId == userId).toList();
          } else {
            _filteredEvents = _events.where((event) => 
              event.hostId != userId // Show all events in discovery
            ).toList();
          }
        });

        // Trigger lazy loading of discovery data if switching to Barati mode
        if (_currentType == UserRole.baratiMember) {
          _loadDiscoveryData();
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? Theme.of(context).colorScheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(25),
        ),
        child: Text(
          label,
          style: GoogleFonts.montserrat(
            color: isSelected ? Colors.white : Colors.grey,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10.0),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFB2DFDB), width: 2),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFB2DFDB).withOpacity(0.3),
                    blurRadius: 10,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: CircleAvatar(
                radius: 32,
                backgroundColor: Colors.white,
                backgroundImage: _profileImageUrl != null && _profileImageUrl!.startsWith('http')
                    ? NetworkImage(_profileImageUrl!) as ImageProvider
                    : _profileImageUrl != null
                        ? MemoryImage(base64Decode(_profileImageUrl!))
                        : const AssetImage('assets/images/default_avatar.png'),
                child: _profileImageUrl == null
                    ? Icon(Icons.person, size: 32, color: theme.colorScheme.primary.withOpacity(0.5))
                    : null,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Welcome, $_firstName!',
                    style: GoogleFonts.playfairDisplay(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '- The Wedding Festivities Begin',
                    style: GoogleFonts.montserrat(
                      fontSize: 13,
                      color: Colors.black54,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.2,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title, {String? action, Widget? suffix}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 24,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  borderRadius: BorderRadius.circular(2),
                  boxShadow: [
                    BoxShadow(
                      color: theme.colorScheme.primary.withOpacity(0.3),
                      blurRadius: 8,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                title, 
                style: GoogleFonts.playfairDisplay(
                  fontSize: 22, 
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
          if (suffix != null) suffix,
          if (action != null)
            TextButton(
              onPressed: () {}, 
              child: Text(
                action, 
                style: GoogleFonts.montserrat(
                  color: theme.colorScheme.secondary, 
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildApprovedEventsList() {
    if (_isLoading) {
      return const Center(child: BaratiLoader(isFullScreen: false));
    }

    final now = DateTime.now();
    final approvedApps = _userApplications.where((app) {
      final event = _events.firstWhere((e) => e.id == app.eventId, orElse: () => BaratiEvent(id: 'dummy', hostId: '', title: '', description: '', date: DateTime.now(), location: '', eventType: EventType.other, neededRoles: [], imageUrl: '', city: '', state: '', country: 'India'));
      return event.id != 'dummy' && event.date.isAfter(now) && app.isApproved;
    }).toList();

    final Map<String, List<RoleApplication>> groupedApps = {};
    for (var app in approvedApps) {
      groupedApps.putIfAbsent(app.eventId, () => []).add(app);
    }

    return SizedBox(
      height: 240,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        scrollDirection: Axis.horizontal,
        itemCount: groupedApps.length,
        itemBuilder: (context, index) {
          final eventId = groupedApps.keys.elementAt(index);
          final event = _events.firstWhere((e) => e.id == eventId);
          final apps = groupedApps[eventId]!;

          return GestureDetector(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (context) => EventDetailsScreen(event: event)),
            ).then((_) => _loadData()),
            child: _buildModernEventCard(
              event,
              isApproved: true,
              applications: apps,
              onWithdraw: () async {
                 final confirm = await showDialog<bool>(
                   context: context,
                   builder: (context) => AlertDialog(
                     title: const Text('Withdraw Request'),
                     content: const Text('Are you sure you want to withdraw from this approved event?'),
                     actions: [
                       TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                       TextButton(
                         onPressed: () => Navigator.pop(context, true),
                         style: TextButton.styleFrom(foregroundColor: Colors.red),
                         child: const Text('Withdraw'),
                       ),
                     ],
                   ),
                 );
                 if (confirm == true) {
                   for (var app in apps) {
                     await SupabaseService().cancelApplication(app.id, app.eventId, app.applicantId);
                   }
                   _loadData();
                 }
              }
            ),
          );
        },
      ),
    );
  }

  Widget _buildWeddingEventsList({bool isPast = false}) {
    final now = DateTime.now();
    final eventsToShow = isPast 
        ? _filteredEvents.where((e) => e.date.isBefore(now)).toList()
        : _filteredEvents.where((e) => e.date.isAfter(now)).toList();

    if (_isDiscoveryLoading || (eventsToShow.isEmpty && !_isDiscoveryLoaded)) {
      if (isPast) return const SizedBox.shrink(); // Don't show skeleton for past events
      return SizedBox(
        height: 240,
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          scrollDirection: Axis.horizontal,
          itemCount: 2,
          itemBuilder: (context, index) => _buildSkeletonEventCard(),
        ),
      );
    }

    if (eventsToShow.isEmpty) {
      return const SizedBox.shrink();
    }

    return SizedBox(
      height: 240,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        scrollDirection: Axis.horizontal,
        itemCount: eventsToShow.length,
        itemBuilder: (context, index) {
          final event = eventsToShow[index];
          final eventApps = _userApplications.where((a) => a.eventId == event.id).toList();
          return GestureDetector(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (context) => EventDetailsScreen(event: event)),
            ).then((_) => _loadData()),
            child: _buildModernEventCard(event, applications: eventApps),
          );
        },
      ),
    );
  }

  Widget _buildCardIconButton(IconData icon, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.9),
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 4)],
        ),
        child: Icon(icon, color: color, size: 18),
      ),
    );
  }

  Color _getEventTypeColor(EventType type) {
    switch (type) {
      case EventType.marriage: return Colors.pink;
      case EventType.haldi: return Colors.orange;
      case EventType.mehndi: return Colors.green;
      case EventType.sangeet: return Colors.indigo;
      case EventType.reception: return Colors.deepPurple;
      case EventType.engagement: return Colors.teal;
      default: return Colors.blue;
    }
  }

  Widget _buildModernEventCard(BaratiEvent event, {
    bool isHost = false, 
    bool isPast = false, 
    bool isApproved = false, 
    VoidCallback? onWithdraw,
    List<RoleApplication> applications = const [],
  }) {
    final sortedApps = applications.toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));
    final theme = Theme.of(context);
    final guestsConfirmed = event.approvedMemberIds.length;
    final isMatch = !isHost && !isPast && !isApproved && applications.isEmpty && event.neededRoles.any((r) => 
      _userRoles.contains(r.role) && 
      EventRole.matchGender(_userGender ?? 'Other', r.gender)
    );
    
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        width: 250,
        margin: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFFE1BEE7), // Soft Lavender
            const Color(0xFFA8E6CF), // Mint
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Container(
        margin: const EdgeInsets.all(1.5),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(31),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
                  child: Container(
                    height: 90,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      image: DecorationImage(
                        image: event.imageUrl.startsWith('http') 
                            ? NetworkImage(event.imageUrl) as ImageProvider
                            : (event.imageUrl.startsWith('assets/') 
                                ? AssetImage(event.imageUrl) as ImageProvider
                                : MemoryImage(base64Decode(event.imageUrl))),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 15,
                  left: 15,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.9),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: _getEventTypeColor(event.eventType),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          event.eventType.name.toUpperCase(),
                          style: GoogleFonts.montserrat(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (isMatch)
                  Positioned(
                    top: 15,
                    right: 15,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.green.withOpacity(0.9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'MATCH',
                        style: GoogleFonts.montserrat(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.white),
                      ),
                    ),
                  ),
                if (onWithdraw != null)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: _buildCardIconButton(Icons.cancel_outlined, Colors.red, onWithdraw),
                  ),
                if (isHost && !isPast)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Row(
                      children: [
                        _buildCardIconButton(Icons.edit_outlined, Colors.blue, () async {
                           final result = await Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => AddEventScreen(eventToEdit: event)),
                          );
                          if (result == true) _loadData();
                        }),
                        const SizedBox(width: 8),
                        _buildCardIconButton(Icons.delete_outline, Colors.red, () async {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('Delete Event'),
                              content: const Text('Are you sure you want to delete this event?'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                                TextButton(
                                  onPressed: () => Navigator.pop(context, true),
                                  style: TextButton.styleFrom(foregroundColor: Colors.red),
                                  child: const Text('Delete'),
                                ),
                              ],
                            ),
                          );
                          if (confirm == true) {
                            await SupabaseService().deleteEvent(event.id);
                            _loadData();
                          }
                        }),
                      ],
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 8.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    DateFormat('dd MMM | h:mm a').format(event.date),
                    style: GoogleFonts.montserrat(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.black54,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    StringUtils.toTitleCase(event.title),
                    style: GoogleFonts.playfairDisplay(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(Icons.location_on, size: 12, color: theme.colorScheme.primary.withOpacity(0.5)),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          event.city.isNotEmpty ? '${event.city}, ${event.state}' : event.state,
                          style: GoogleFonts.montserrat(
                            fontSize: 10,
                            color: Colors.grey[600],
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(Icons.people_outline, size: 20, color: Colors.black87),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '$guestsConfirmed ${guestsConfirmed == 1 ? 'Guest' : 'Guests'}',
                                    style: GoogleFonts.montserrat(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    isPast ? 'Attended' : 'Confirmed',
                                    style: GoogleFonts.montserrat(
                                      fontSize: 10,
                                      color: Colors.grey[600],
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Row(
                          children: [
                            Icon(
                              isPast ? Icons.star : Icons.info_outline, 
                              size: 20, 
                              color: isPast ? Colors.amber : Colors.black87
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isPast 
                                      ? (ReputationLogic.calculateEventRating(event.id, _allApplications)?.toStringAsFixed(1) ?? 'N/A')
                                      : '${event.neededRoles.length} Roles',
                                    style: GoogleFonts.montserrat(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    isPast ? 'Guest Rating' : 'Required',
                                    style: GoogleFonts.montserrat(
                                      fontSize: 10,
                                      color: Colors.grey[600],
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (sortedApps.isNotEmpty && !isHost) 
                    _buildApplicationStatusInfo(sortedApps, isPast: isPast),
                  if (isHost && !isPast) ...[
                    Builder(
                      builder: (context) {
                        final pendingCount = _allApplications.where((a) => a.eventId == event.id && a.status == ApplicationStatus.pending).length;
                        if (pendingCount == 0) return const SizedBox.shrink();
                        
                        return Column(
                          children: [
                            const SizedBox(height: 8),
                            const Divider(height: 1),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Pending Requests',
                                  style: GoogleFonts.montserrat(fontSize: 10, color: Colors.grey[600]),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).colorScheme.primary.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '$pendingCount',
                                    style: GoogleFonts.montserrat(
                                      fontSize: 10, 
                                      fontWeight: FontWeight.bold,
                                      color: Theme.of(context).colorScheme.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
  Widget _buildMyApplicationsList({bool isPast = false}) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    
    final filteredApps = _userApplications.where((app) {
      final event = _events.firstWhere((e) => e.id == app.eventId, orElse: () => _events[0]);
      if (isPast) {
        // Attended events: past and approved
        return event.date.isBefore(now) && app.isApproved;
      } else {
        // Active applications: 
        // 1. Future events (any status)
        // 2. Past events that were approved (Wait, no, those are in 'Attended')
        // 3. Past events where application is pending/invitation is pending? No, those should be expired.
        
        // Only show future events in active applications, 
        // OR past events if they were approved (but wait, that's what 'isPast' true handles).
        // Actually, let's keep it simple: Active = Future events only, 
        // or specifically pending things for future events.
        
        if (event.date.isBefore(now)) {
          return false; 
        }
        return !app.isApproved;
      }
    }).toList();

    if (filteredApps.isEmpty) {
      return Container(
        height: 120,
        margin: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.grey[200]!),
        ),
        child: Center(
          child: Text(isPast ? 'No attended events yet.' : 'No active applications.', style: GoogleFonts.montserrat(color: Colors.grey)),
        ),
      );
    }

    final Map<String, List<RoleApplication>> groupedApps = {};
    for (var app in filteredApps) {
      groupedApps.putIfAbsent(app.eventId, () => []).add(app);
    }

    return SizedBox(
      height: isPast ? 280 : 240,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        scrollDirection: Axis.horizontal,
        itemCount: groupedApps.length,
        itemBuilder: (context, index) {
          final eventId = groupedApps.keys.elementAt(index);
          final apps = groupedApps[eventId]!;
          final event = _events.firstWhere((e) => e.id == eventId, orElse: () => _events[0]);

          return GestureDetector(
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (context) => EventDetailsScreen(event: event)),
              ).then((_) => _loadData());
            },
            child: Column(
              children: [
                _buildModernEventCard(
                  event, 
                  isPast: isPast, 
                  isApproved: apps.any((a) => a.isApproved),
                  applications: apps,
                ),
                if (!isPast && apps.any((a) => a.status != ApplicationStatus.declined && a.status != ApplicationStatus.withdrawn))
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () async {
                        final app = apps.firstWhere((a) => a.status != ApplicationStatus.declined && a.status != ApplicationStatus.withdrawn);
                        await SupabaseService().cancelApplication(app.id, app.eventId, app.applicantId);
                        _loadData();
                      },
                      icon: const Icon(Icons.cancel_outlined, size: 16, color: Colors.red),
                      label: const Text('Withdraw', style: TextStyle(color: Colors.red, fontSize: 12)),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _eventTypeBadge(EventType type) {
    Color color;
    switch (type) {
      case EventType.marriage: color = Colors.pink; break;
      case EventType.haldi: color = Colors.orange; break;
      case EventType.mehndi: color = Colors.green; break;
      case EventType.sangeet: color = Colors.indigo; break;
      case EventType.reception: color = Colors.deepPurple; break;
      case EventType.engagement: color = Colors.teal; break;
      default: color = Colors.blue;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
      child: Text(
        type.name.replaceAllMapped(RegExp(r'([A-Z])'), (match) => ' ${match.group(1)}').toUpperCase(),
        style: GoogleFonts.montserrat(fontSize: 10, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }

  Widget _roleBadge(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(10)),
      child: Text(label, style: GoogleFonts.montserrat(fontSize: 10)),
    );
  }

  Widget _buildMyPossibleRoles(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _userRoles.map((r) => Chip(
          label: Text(r.toLabel()),
          backgroundColor: Theme.of(context).colorScheme.primary.withOpacity(0.1),
          side: BorderSide.none,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        )).toList(),
      ),
    );
  }

  Widget _buildBottomNav(ThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, -5))],
      ),
      child: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) async {
          // Safety: Unfocus any active text fields to prevent "ViewInsets cannot be negative" errors
          // when switching tabs while the keyboard is visible.
          FocusScope.of(context).unfocus();

          if (index == 3) {
            // Activity Tab: Clear notification badge when opened
            final prefs = await SharedPreferences.getInstance();
            int currentTotal = 0;
            for (var app in _allApplications) {
              final event = _events.firstWhere((e) => e.id == app.eventId, orElse: () => BaratiEvent(id: 'dummy', hostId: '', title: '', description: '', date: DateTime.now(), location: '', eventType: EventType.other, neededRoles: [], imageUrl: '', city: '', state: '', country: 'India'));
              if (event.id != 'dummy' && (app.applicantId == _currentUserId || event.hostId == _currentUserId)) {
                currentTotal++;
              }
            }
            await prefs.setInt('barati_lastViewedActivityCount', currentTotal);
            
            // Only reload if data is older than 2 minutes to save data/time
            final now = DateTime.now();
            if (_lastEssentialLoad == null || now.difference(_lastEssentialLoad!).inMinutes >= 2 || _unreadActivityCount > 0) {
              _loadEssentialData(); 
            }
          }

          setState(() {
            _selectedIndex = index;
            if (index == 0) {
              _currentType = UserRole.host;
            } else if (index == 1) {
              _currentType = UserRole.baratiMember;
              // Trigger lazy loading of discovery data when switching to Discover tab
              _loadDiscoveryData();
            }
            
            // Refresh filtered events based on new type
            if (_currentUserId != null) {
              if (_currentType == UserRole.host) {
                _filteredEvents = _events.where((e) => e.hostId == _currentUserId).toList();
              } else {
                _filteredEvents = _events.where((e) => e.hostId != _currentUserId).toList();
              }
            }
          });
        },
        type: BottomNavigationBarType.fixed,
        selectedItemColor: theme.colorScheme.primary,
        unselectedItemColor: Colors.grey,
        showSelectedLabels: true,
        showUnselectedLabels: true,
        selectedLabelStyle: GoogleFonts.montserrat(fontSize: 10, fontWeight: FontWeight.bold),
        unselectedLabelStyle: GoogleFonts.montserrat(fontSize: 10),
        items: [
          const BottomNavigationBarItem(icon: Icon(Icons.dashboard_outlined), activeIcon: Icon(Icons.dashboard), label: 'Host'),
          const BottomNavigationBarItem(icon: Icon(Icons.explore_outlined), activeIcon: Icon(Icons.explore), label: 'Discover'),
          const BottomNavigationBarItem(
            icon: CircleAvatar(
              radius: 20,
              backgroundColor: Color(0xFF8B0000),
              child: Icon(Icons.add, color: Colors.white),
            ),
            label: 'Create',
          ),
          BottomNavigationBarItem(
            icon: Stack(
              children: [
                const Icon(Icons.notifications_outlined),
                if (_unreadActivityCount > 0)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.all(1),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 12,
                        minHeight: 12,
                      ),
                      child: Text(
                        '$_unreadActivityCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 8,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
              ],
            ),
            activeIcon: const Icon(Icons.notifications),
            label: 'Activity',
          ),
          const BottomNavigationBarItem(icon: Icon(Icons.person_outline), activeIcon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }

  Future<void> _logout(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys();
    for (String key in keys) {
      if (key.startsWith('barati_')) {
        await prefs.remove(key);
      }
    }
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/auth', (route) => false);
  }

  String _getStatusText(RoleApplication app) {
    if (app.isInvitation) {
      if (app.status == ApplicationStatus.invitationPending) return 'Invitation';
      if (app.status == ApplicationStatus.invitationAccepted) return 'Accepted';
      if (app.status == ApplicationStatus.invitationDeclined) return 'Declined';
    }
    
    if (app.isApproved) return 'Approved';
    if (app.status == ApplicationStatus.declined) return 'Declined';
    if (app.status == ApplicationStatus.withdrawn) return 'Withdrawn';
    
    return 'Pending';
  }

  Widget _buildApplicationStatusInfo(List<RoleApplication> apps, {bool isPast = false}) {
    return Column(
      children: [
        const SizedBox(height: 4),
        const Divider(height: 1),
        const SizedBox(height: 4),
        ...apps.take(1).map((app) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            children: [
              Icon(isPast ? Icons.verified : _getStatusIcon(app), size: 12, color: _getStatusColor(app)),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  app.appliedRole.toLabel(),
                  style: GoogleFonts.montserrat(fontSize: 10, fontWeight: FontWeight.w500),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                isPast ? 'Attended' : _getStatusText(app),
                style: GoogleFonts.montserrat(fontSize: 9, fontWeight: FontWeight.bold, color: _getStatusColor(app)),
              ),
            ],
          ),
        )),
        if (!isPast) _buildApplicationActionButtons(apps),
      ],
    );
  }

  IconData _getStatusIcon(RoleApplication app) {
    if (app.isApproved) return Icons.check_circle;
    if (app.status == ApplicationStatus.declined || app.status == ApplicationStatus.invitationDeclined) return Icons.cancel;
    if (app.status == ApplicationStatus.withdrawn) return Icons.backspace;
    return Icons.pending;
  }

  Widget _buildApplicationActionButtons(List<RoleApplication> apps) {
     if (apps.any((a) => a.isInvitation && a.status == ApplicationStatus.invitationPending)) {
        final invite = apps.firstWhere((a) => a.isInvitation && a.status == ApplicationStatus.invitationPending);
        return Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () async {
                await SupabaseService().respondToInvitation(invite.id, false, invite.eventId, invite.applicantId);
                _loadData();
              },
              child: const Text('Deny', style: TextStyle(color: Colors.red, fontSize: 10, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(width: 4),
            ElevatedButton(
              onPressed: () async {
                await SupabaseService().respondToInvitation(invite.id, true, invite.eventId, invite.applicantId);
                _loadData();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green, 
                foregroundColor: Colors.white, 
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                minimumSize: const Size(0, 24),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: const Text('Accept', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
            ),
          ],
        );
     }
     return const SizedBox.shrink();
  }

  Color _getStatusColor(RoleApplication app) {
    if (app.isInvitation && app.status == ApplicationStatus.invitationPending) return Colors.blue;
    if (app.isApproved || app.status == ApplicationStatus.invitationAccepted) return Colors.green;
    if (app.status == ApplicationStatus.declined || app.status == ApplicationStatus.invitationDeclined) return Colors.red;
    if (app.status == ApplicationStatus.withdrawn) return Colors.grey;
    return Colors.orange;
  }

  Widget _buildHostDashboard() {
    if (_currentUserId == null) return const SizedBox.shrink();
    
    final futureEvents = EventLogic.filterHostEvents(_events, _currentUserId!, isPast: false);
    final pastEvents = EventLogic.filterHostEvents(_events, _currentUserId!, isPast: true);

    // Calculate host overall rating
    final hostAvg = ReputationLogic.calculateHostRating(_currentUserId!, _allApplications, _events);
    _eventsHostedCount = ReputationLogic.countEventsHosted(_currentUserId!, _events);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        if (_isLoading) ...[
          _buildSectionHeader(context, 'Active Events I am Hosting'),
          const SizedBox(height: 8),
          SizedBox(
            height: 240,
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              scrollDirection: Axis.horizontal,
              itemCount: 1,
              itemBuilder: (context, index) => _buildSkeletonEventCard(),
            ),
          ),
        ] else ...[
          if (futureEvents.isNotEmpty) ...[
            _buildSectionHeader(context, 'Active Events I am Hosting'),
            const SizedBox(height: 8),
            _buildEventsList(futureEvents, isHost: true),
          ],
          if (pastEvents.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildSectionHeader(context, 'Events I have Hosted (History)'),
            const SizedBox(height: 8),
            _buildEventsList(pastEvents, isHost: true, isPast: true),
          ],
          if (futureEvents.isEmpty && pastEvents.isEmpty)
            _buildEmptyState(
              'No events found. Start by creating one!', 
              Icons.add_circle_outline,
              onTap: () async {
                final result = await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const AddEventScreen()),
                );
                if (result == true) _loadData();
              },
            ),
        ],
      ],
    );
  }

  Widget _buildEventsList(List<BaratiEvent> events, {bool isHost = false, bool isPast = false}) {
    if (_isLoading && events.isEmpty) {
      return SizedBox(
        height: 350,
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          scrollDirection: Axis.horizontal,
          itemCount: 2,
          itemBuilder: (context, index) => _buildSkeletonEventCard(),
        ),
      );
    }

    return SizedBox(
      height: 240,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        scrollDirection: Axis.horizontal,
        itemCount: events.length,
        itemBuilder: (context, index) {
          final event = events[index];
          return GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => EventDetailsScreen(event: event)),
            ).then((_) => _loadData()),
            child: _buildModernEventCard(event, isHost: isHost, isPast: isPast),
          );
        },
      ),
    );
  }

  Widget _buildSkeletonEventCard() {
    final theme = Theme.of(context);
    return Container(
      width: 250,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 15, offset: const Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 120,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
            ),
          ).animate(onPlay: (c) => c.repeat()).shimmer(duration: 1500.ms, color: theme.colorScheme.primary.withOpacity(0.1)),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 100,
                  height: 12,
                  decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(6)),
                ).animate(onPlay: (c) => c.repeat()).shimmer(duration: 1500.ms, delay: 200.ms, color: theme.colorScheme.primary.withOpacity(0.1)),
                const SizedBox(height: 8),
                Container(
                  width: 180,
                  height: 18,
                  decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(9)),
                ).animate(onPlay: (c) => c.repeat()).shimmer(duration: 1500.ms, delay: 400.ms, color: theme.colorScheme.primary.withOpacity(0.1)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(color: Colors.grey[100], shape: BoxShape.circle),
                    ).animate(onPlay: (c) => c.repeat()).shimmer(duration: 1500.ms, delay: 600.ms, color: theme.colorScheme.primary.withOpacity(0.1)),
                    const SizedBox(width: 8),
                    Container(
                      width: 80,
                      height: 12,
                      decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(6)),
                    ).animate(onPlay: (c) => c.repeat()).shimmer(duration: 1500.ms, delay: 600.ms, color: theme.colorScheme.primary.withOpacity(0.1)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(String message, IconData icon, {VoidCallback? onTap}) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.all(40),
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.9),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: theme.colorScheme.primary.withOpacity(0.1)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Icon(icon, size: 48, color: theme.colorScheme.primary.withOpacity(0.3)),
            const SizedBox(height: 16),
            Text(
              message, 
              textAlign: TextAlign.center, 
              style: GoogleFonts.montserrat(
                color: Colors.grey[600],
                fontWeight: FontWeight.w500,
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(height: 12),
              Text(
                'Tap to get started',
                style: GoogleFonts.montserrat(
                  color: theme.colorScheme.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showEventFilterSheet() {
    final theme = Theme.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          // Recalculate options dynamically inside the builder to reflect changes in selection
          final countries = _events.map((e) => e.country).toSet().where((c) => c.isNotEmpty).toList()..sort();
          final states = _events
              .where((e) => _filterCountry == null || e.country == _filterCountry)
              .map((e) => e.state)
              .toSet()
              .where((s) => s.isNotEmpty)
              .toList()
              ..sort();
          final cities = _events
              .where((e) => (_filterCountry == null || e.country == _filterCountry) && (_filterState == null || e.state == _filterState))
              .map((e) => e.city)
              .toSet()
              .where((c) => c.isNotEmpty)
              .toList()
              ..sort();

          // Safety check: Ensure selected value is still valid in the current list
          if (_filterCountry != null && !countries.contains(_filterCountry)) _filterCountry = null;
          if (_filterState != null && !states.contains(_filterState)) _filterState = null;
          if (_filterCity != null && !cities.contains(_filterCity)) _filterCity = null;

          return Container(
            height: MediaQuery.of(context).size.height * 0.75,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
            ),
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Filter Events', style: GoogleFonts.playfairDisplay(fontSize: 24, fontWeight: FontWeight.bold)),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _filterCountry = null;
                          _filterState = null;
                          _filterCity = null;
                          _filterRole = null;
                          _filterOnlyMatchesMyRoles = false;
                          _applyInitialFiltering(_currentUserId!);
                        });
                        Navigator.pop(context);
                      },
                      child: const Text('Reset All'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Expanded(
                  child: ListView(
                    children: [
                      _buildFilterLabel('Country'),
                      DropdownButtonFormField<String>(
                        value: _filterCountry,
                        items: [
                          const DropdownMenuItem(value: null, child: Text('All Countries')),
                          ...countries.map((c) => DropdownMenuItem(value: c, child: Text(c))),
                        ],
                        onChanged: (val) {
                          setSheetState(() {
                            _filterCountry = val;
                            _filterState = null; // Clear dependent filters
                            _filterCity = null;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      _buildFilterLabel('State'),
                      DropdownButtonFormField<String>(
                        value: _filterState,
                        items: [
                          const DropdownMenuItem(value: null, child: Text('All States')),
                          ...states.map((s) => DropdownMenuItem(value: s, child: Text(s))),
                        ],
                        onChanged: (val) {
                          setSheetState(() {
                            _filterState = val;
                            _filterCity = null; // Clear dependent filter
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      _buildFilterLabel('City / District'),
                      DropdownButtonFormField<String>(
                        value: _filterCity,
                        items: [
                          const DropdownMenuItem(value: null, child: Text('All Cities')),
                          ...cities.map((c) => DropdownMenuItem(value: c, child: Text(c))),
                        ],
                        onChanged: (val) {
                          setSheetState(() => _filterCity = val);
                        },
                      ),
                      const SizedBox(height: 16),
                      _buildFilterLabel('Required Role'),
                      DropdownButtonFormField<FamilyRole>(
                        value: _filterRole,
                        items: [
                          const DropdownMenuItem(value: null, child: Text('Any Role')),
                          ...FamilyRole.values.map((r) => DropdownMenuItem(value: r, child: Text(r.toLabel()))),
                        ],
                        onChanged: (val) {
                          setSheetState(() => _filterRole = val);
                        },
                      ),
                      const SizedBox(height: 20),
                      SwitchListTile(
                        title: Text('Only events requiring my roles', style: GoogleFonts.montserrat(fontSize: 14, fontWeight: FontWeight.w600)),
                        subtitle: Text('Shows events where you match age/gender requirements', style: GoogleFonts.montserrat(fontSize: 12)),
                        value: _filterOnlyMatchesMyRoles,
                        activeColor: theme.colorScheme.primary,
                        onChanged: (val) {
                          setSheetState(() => _filterOnlyMatchesMyRoles = val);
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() {
                        _applyInitialFiltering(_currentUserId!);
                      });
                      Navigator.pop(context);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('Apply Filters'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildFilterLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Text(label, style: GoogleFonts.montserrat(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey[700])),
    );
  }
}
