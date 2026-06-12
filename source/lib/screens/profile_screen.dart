import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../widgets/barati_loader.dart';
import 'package:csc_picker_plus/csc_picker_plus.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:convert';
import 'home_screen.dart';
import '../services/supabase_service.dart';
import '../models/models.dart';

class ProfileScreen extends StatefulWidget {
  final bool isEditMode;
  const ProfileScreen({super.key, this.isEditMode = false});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _nameController = TextEditingController();
  final _bioController = TextEditingController();
  final _cityController = TextEditingController();
  final _stateController = TextEditingController();
  final _professionController = TextEditingController();
  final _educationController = TextEditingController();
  final _languagesController = TextEditingController();
  String _mobileNumber = '';
  
  String? _selectedCountry;
  String? _selectedState;
  String? _selectedCity;
  
  String? _selectedGender;
  String? _selectedMaritalStatus;
  int _age = 25;
  DateTime? _selectedDOB;
  final TextEditingController _dobController = TextEditingController();
  String? _base64Image;
  List<String> _selectedRoles = [];
  UserRole _currentUserRole = UserRole.host;
  bool _isLoading = true;

  String _selectedSector = 'Select Sector';
  final Map<String, List<String>> _professionsBySector = {
    'Select Sector': [],
    'Agriculture': ['Farmer', 'Organic Farming', 'Dairy Business', 'Agri-Business', 'Fisheries', 'Poultry Farmer', 'Horticulturist', 'Floriculturist', 'Other'],
    'Education': ['Teacher', 'Primary Teacher', 'Professor', 'Lecturer', 'Principal/Headmaster', 'Coaching/Tutor', 'Yoga Instructor', 'Trainer', 'Other'],
    'Government': ['Civil Services (IAS/IPS)', 'PCS/State Service', 'Public Sector (PSU)', 'Defence/Military', 'Police/Paramilitary', 'Banking (Govt)', 'Railway', 'Education (Govt)', 'Healthcare (Govt)', 'Local Body (Panchayat/Municipal)', 'Postal/Other Dept', 'Other'],
    'Private': ['Software Engineer/IT', 'Marketing/Sales', 'Finance/Accounting', 'HR/Operations', 'Consulting', 'Design/Creative', 'Media/Journalism', 'Healthcare (Private)', 'Manufacturing/Factory', 'Retail/Hospitality', 'Real Estate/Construction', 'Other'],
    'Digital / Social Media': ['Content Creator', 'Influencer', 'YouTuber/Blogger', 'Digital Marketing', 'Social Media Manager', 'SEO Expert', 'Video Editor', 'Graphic Designer', 'Other'],
    'Self-Employed / Business': ['Business Owner', 'Trader', 'Manufacturer', 'Real Estate Developer', 'Transport/Logistics', 'Shopkeeper', 'Contractor', 'Freelancer', 'Other'],
    'Healthcare': ['Doctor', 'Nurse', 'Pharmacist', 'Lab Technician', 'Physiotherapist', 'Dentist', 'Veterinary', 'Psychologist', 'Other'],
    'Judiciary & Legal': ['Advocate/Lawyer', 'Judge', 'Notary', 'Legal Consultant', 'Legal Clerk', 'Other'],
    'Professional': ['Chartered Accountant (CA)', 'Architect', 'Company Secretary (CS)', 'Engineer (Consultant)', 'Scientist', 'Artist/Writer', 'Interior Designer', 'Fashion Designer', 'Other'],
    'Banking & Insurance': ['Bank Manager', 'Relationship Manager', 'Insurance Agent', 'Loan Officer', 'Stock Broker', 'Wealth Manager', 'Other'],
    'Skilled Trade': ['Electrician', 'Plumber', 'Carpenter', 'Mechanic', 'Welder', 'Technician', 'AC/Appliance Repair', 'Other'],
    'Services & Security': ['Delivery Partner', 'Driver (Professional)', 'Security In-charge', 'Security Guard', 'Housekeeping Manager', 'Facility Management', 'Other'],
    'Media & Entertainment': ['Journalist', 'Photographer/Videographer', 'Event Planner', 'Musician/Singer', 'Actor/Performer', 'Anchor/Emcee', 'Other'],
    'Student': ['High School', 'Undergraduate', 'Postgraduate', 'PhD/Research', 'UPSC/Civil Services Aspirant', 'Medical/Engineering Aspirant', 'Other'],
    'Home Maker': ['Home Maker'],
    'Retired': ['Retired'],
    'Other': ['Other']
  };
  bool _isCustomProfession = false;
  
  String _selectedEducationLevel = 'Select Education';
  String _selectedDegree = 'Select Degree';
  final List<String> _educationLevels = ['Select Education', 'High School', 'Intermediate', 'Graduation', 'Post Graduation', 'Doctorate (PhD)', 'Diploma', 'Other'];
  final Map<String, List<String>> _degreesByLevel = {
    'Select Education': [],
    'Graduation': ['Select Degree', 'BA', 'B.Com', 'B.Sc', 'B.Tech', 'BCA', 'BBA', 'MBBS', 'LLB', 'Other'],
    'Post Graduation': ['Select Degree', 'MA', 'M.Com', 'M.Sc', 'M.Tech', 'MCA', 'MBA', 'MD', 'LLM', 'Other'],
  };

  List<String> _selectedLanguages = [];
  final List<String> _indianLanguages = ['Hindi', 'English', 'Bengali', 'Marathi', 'Telugu', 'Tamil', 'Gujarati', 'Urdu', 'Kannada', 'Odia', 'Malayalam', 'Punjabi', 'Assamese', 'Maithili', 'Santali', 'Kashmiri', 'Nepali', 'Konkani', 'Sindhi', 'Dogri', 'Manipuri', 'Bodo', 'Sanskrit'];

  final _customEducationLevelController = TextEditingController();
  final _customDegreeController = TextEditingController();

  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _loadProfileData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _professionController.dispose();
    _educationController.dispose();
    _languagesController.dispose();
    _customEducationLevelController.dispose();
    _customDegreeController.dispose();
    super.dispose();
  }

  void _parseAndSetEducation(String edu) {
    _educationController.text = edu;
    if (edu.isEmpty || edu == 'Select Education') return;

    final exactLevelMatch = _educationLevels.firstWhere(
      (l) => l.toLowerCase() == edu.toLowerCase(),
      orElse: () => ''
    );

    if (exactLevelMatch.isNotEmpty) {
      _selectedEducationLevel = exactLevelMatch;
      _selectedDegree = 'Select Degree';
      return;
    }

    if (edu.contains(' (')) {
      final parts = edu.split(' (');
      final levelInput = parts[0];
      
      _selectedEducationLevel = _educationLevels.firstWhere(
        (l) => l.toLowerCase() == levelInput.toLowerCase(),
        orElse: () => 'Other'
      );
      
      if (_selectedEducationLevel == 'Other') {
        _customEducationLevelController.text = levelInput;
      }
      
      final degreePartInput = parts[1].replaceAll(')', '');
      final levelDegrees = _degreesByLevel[_selectedEducationLevel] ?? [];
      
      _selectedDegree = levelDegrees.firstWhere(
        (d) => d.toLowerCase() == degreePartInput.toLowerCase(),
        orElse: () => 'Other'
      );
      
      if (_selectedDegree == 'Other') {
        _customDegreeController.text = degreePartInput;
      }
    } else {
      _selectedEducationLevel = _educationLevels.firstWhere(
        (l) => l.toLowerCase() == edu.toLowerCase(),
        orElse: () => 'Other'
      );
      
      if (_selectedEducationLevel == 'Other') {
        _customEducationLevelController.text = edu;
      }
    }
  }

  void _parseAndSetProfession(String sector, String prof) {
    _selectedSector = _professionsBySector.keys.firstWhere(
      (s) => s.toLowerCase() == sector.toLowerCase(),
      orElse: () => 'Select Sector'
    );
    _professionController.text = prof;
    
    if (_selectedSector != 'Select Sector') {
      final listForSector = _professionsBySector[_selectedSector] ?? [];
      final bool isPredefined = listForSector.any((p) => p.toLowerCase() == prof.toLowerCase());
      
      if (isPredefined) {
        _isCustomProfession = false;
        _professionController.text = listForSector.firstWhere((p) => p.toLowerCase() == prof.toLowerCase());
      } else if (prof.isNotEmpty) {
        _isCustomProfession = true;
      } else {
        _isCustomProfession = false;
      }
    }
  }

  Future<void> _loadProfileData() async {
    final prefs = await SharedPreferences.getInstance();
    _mobileNumber = prefs.getString('barati_mobileNumber') ?? '';
    
    try {
      final cloudProfile = await SupabaseService().getProfile(_mobileNumber);
      
      if (cloudProfile != null) {
        _currentUserRole = cloudProfile.userRole;
        _nameController.text = cloudProfile.name;
        _bioController.text = cloudProfile.bio;
        _cityController.text = cloudProfile.city;
        _selectedCity = cloudProfile.city;
        _selectedCountry = cloudProfile.country;
        _stateController.text = cloudProfile.state;
        _selectedState = cloudProfile.state;
        _parseAndSetProfession(cloudProfile.sector, cloudProfile.profession);
        _parseAndSetEducation(cloudProfile.education);
        _selectedLanguages = cloudProfile.languages;
        _languagesController.text = cloudProfile.languages.join(', ');
        _base64Image = cloudProfile.profileImageUrl;
        _selectedGender = cloudProfile.gender;
        _selectedMaritalStatus = cloudProfile.maritalStatus;
        _selectedDOB = cloudProfile.dateOfBirth;
        if (_selectedDOB != null) {
          _dobController.text = DateFormat('dd/MM/yyyy').format(_selectedDOB!);
        }
        _age = cloudProfile.age;
        
        // Filter out roles that don't match the gender (prevents corrupted data display)
        _selectedRoles = cloudProfile.possibleRoles
            .where((r) => r.isValidForGender(_selectedGender ?? 'Other'))
            .map((r) => r.toLabel())
            .toList();
        
        if (mounted) setState(() {});
      } else {
        // Local fallback - only if mobile number matches what's in local prefs
        // Actually, AuthScreen now clears these if number changes, so this is safer.
        _nameController.text = prefs.getString('barati_userName') ?? '';
        _bioController.text = prefs.getString('barati_userBio') ?? '';
        _cityController.text = prefs.getString('barati_userCity') ?? '';
        _selectedCity = _cityController.text;
        _selectedCountry = prefs.getString('barati_userCountry') ?? 'India';
        _stateController.text = prefs.getString('barati_userState') ?? '';
        _selectedState = _stateController.text;
        _parseAndSetProfession(prefs.getString('barati_userSector') ?? 'Select Sector', prefs.getString('barati_userProfession') ?? '');
        _parseAndSetEducation(prefs.getString('barati_userEducation') ?? '');
        _selectedLanguages = prefs.getStringList('barati_userLanguages') ?? [];
        _languagesController.text = _selectedLanguages.join(', ');
        _base64Image = prefs.getString('barati_userImageBase64');
        _selectedGender = prefs.getString('barati_userGender');
        _selectedMaritalStatus = prefs.getString('barati_userMaritalStatus');
        String? dobStr = prefs.getString('barati_userDOB');
        if (dobStr != null) {
          _selectedDOB = DateTime.parse(dobStr);
          _dobController.text = DateFormat('dd/MM/yyyy').format(_selectedDOB!);
        }
        _age = prefs.getInt('barati_userAge') ?? 25;
        _selectedRoles = prefs.getStringList('barati_userRoles') ?? [];
        if (mounted) setState(() {});
      }
    } catch (e) {
      debugPrint('Error loading profile: $e');
    }
    setState(() {
      _isLoading = false;
    });
  }

  List<String> _getRolesForGender(String gender) {
    return FamilyRole.values
        .where((role) => role.isValidForGender(gender))
        .map((role) => role.toLabel())
        .toList();
  }

  Future<void> _pickImage() async {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Choose Profile Photo', style: GoogleFonts.playfairDisplay(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            ListTile(
              leading: const Icon(Icons.photo_library, color: Colors.blue),
              title: const Text('Upload from Gallery'),
              onTap: () async {
                Navigator.pop(context);
                final XFile? image = await _picker.pickImage(
                  source: ImageSource.gallery,
                  imageQuality: 30,
                  maxWidth: 400,
                );
                if (image != null) _processImage(image);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Colors.green),
              title: const Text('Capture with Camera'),
              onTap: () async {
                Navigator.pop(context);
                final XFile? image = await _picker.pickImage(
                  source: ImageSource.camera,
                  imageQuality: 30,
                  maxWidth: 400,
                );
                if (image != null) _processImage(image);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _processImage(XFile image) async {
    final bytes = await image.readAsBytes();
    setState(() {
      _base64Image = base64Encode(bytes);
    });
  }

  Future<void> _saveProfile() async {
    if (_base64Image == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please upload a profile picture')));
      return;
    }
    if (_nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter your full name')));
      return;
    }
    if (_stateController.text.trim().isEmpty || _stateController.text.contains('Select State')) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select your state')));
      return;
    }
    if (_cityController.text.trim().isEmpty || _cityController.text.contains('Select City')) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select your city')));
      return;
    }
    if (_selectedSector == 'Select Sector') {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select your employment sector')));
      return;
    }
    if (_professionController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select or enter your profession')));
      return;
    }
    if (_selectedEducationLevel == 'Select Education') {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select your education level')));
      return;
    }
    if (_degreesByLevel.containsKey(_selectedEducationLevel) && _selectedDegree == 'Select Degree') {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select your degree')));
      return;
    }
    if (_selectedLanguages.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select at least one language')));
      return;
    }
    if (_selectedGender == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select your gender')));
      return;
    }
    if (_selectedMaritalStatus == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select your marital status')));
      return;
    }
    if (_selectedDOB == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select your date of birth')));
      return;
    }
    if (_selectedRoles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select at least one role you can play')));
      return;
    }
    if (_bioController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please write a short bio')));
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('barati_userName', _nameController.text);
    await prefs.setString('barati_userBio', _bioController.text);
    await prefs.setString('barati_userCity', _cityController.text);
    await prefs.setString('barati_userState', _stateController.text);
    await prefs.setString('barati_userCountry', _selectedCountry ?? 'India');
    await prefs.setString('barati_userSector', _selectedSector);
    await prefs.setString('barati_userProfession', _professionController.text);
    await prefs.setString('barati_userEducation', _educationController.text);
    await prefs.setStringList('barati_userLanguages', _selectedLanguages);
    if (_base64Image != null) await prefs.setString('barati_userImageBase64', _base64Image!);
    if (_selectedGender != null) await prefs.setString('barati_userGender', _selectedGender!);
    if (_selectedMaritalStatus != null) await prefs.setString('barati_userMaritalStatus', _selectedMaritalStatus!);
    if (_selectedDOB != null) await prefs.setString('barati_userDOB', _selectedDOB!.toIso8601String());
    await prefs.setInt('barati_userAge', _age);
    await prefs.setStringList('barati_userRoles', _selectedRoles);
    await prefs.setBool('barati_hasProfile', true);

    final cleanCity = (_selectedCity == null || _selectedCity == 'City' || _selectedCity!.contains('Select City')) ? '' : _selectedCity!;
    final cleanState = (_selectedState == null || _selectedState == 'State' || _selectedState!.contains('Select State')) ? '' : _selectedState!;

    // Save to Supabase
    final user = BaratiUser(
      id: _mobileNumber,
      name: _nameController.text,
      age: _age,
      gender: _selectedGender!,
      userRole: _currentUserRole,
      possibleRoles: _selectedRoles.map((r) => FamilyRoleHelper.fromLabel(r)).toList(),
      bio: _bioController.text,
      profileImageUrl: _base64Image,
      city: cleanCity,
      state: cleanState,
      country: _selectedCountry ?? 'India',
      sector: _selectedSector,
      profession: _professionController.text,
      education: _educationController.text,
      languages: _selectedLanguages,
      maritalStatus: _selectedMaritalStatus!,
      dateOfBirth: _selectedDOB,
    );
    
    await SupabaseService().upsertProfile(user);

    if (!mounted) return;

    if (widget.isEditMode) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile updated successfully!')));
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (context) => const HomeScreen()));
    }
  }

  Future<void> _deleteProfile() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete Profile', style: GoogleFonts.playfairDisplay(fontWeight: FontWeight.bold, color: Colors.red)),
        content: const Text('Are you sure you want to delete your profile? This will delete all your hosted events, applications, and ratings. This action cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => _isLoading = true);
      try {
        await SupabaseService().deleteProfile(_mobileNumber);
        
        final prefs = await SharedPreferences.getInstance();
        // Clear all user-related local data
        await prefs.remove('barati_userName');
        await prefs.remove('barati_userBio');
        await prefs.remove('barati_userCity');
        await prefs.remove('barati_userState');
        await prefs.remove('barati_userProfession');
        await prefs.remove('barati_userEducation');
        await prefs.remove('barati_userLanguages');
        await prefs.remove('barati_userImageBase64');
        await prefs.remove('barati_userGender');
        await prefs.remove('barati_userAge');
        await prefs.remove('barati_userRoles');
        await prefs.remove('barati_hasProfile');
        await prefs.remove('barati_isLoggedIn');
        await prefs.remove('barati_user_id');

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile deleted successfully')));
        Navigator.of(context).pushNamedAndRemoveUntil('/auth', (route) => false);
      } catch (e) {
        debugPrint('Error deleting profile: $e');
        if (mounted) {
          setState(() => _isLoading = false);
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to delete profile. Please try again.')));
        }
      }
    }
  }

  Future<void> _showDeveloperConnectDialog() async {
    String selectedOption = 'Provide Feedback';
    final descriptionController = TextEditingController();

    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Connect to Developer', style: GoogleFonts.playfairDisplay(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: selectedOption,
                decoration: const InputDecoration(labelText: 'Purpose'),
                items: ['Provide Feedback', 'Raise a Bug', 'Request a Feature']
                    .map((opt) => DropdownMenuItem(value: opt, child: Text(opt)))
                    .toList(),
                onChanged: (val) => setDialogState(() => selectedOption = val!),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: descriptionController,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: 'Describe your issue/feedback...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final description = descriptionController.text.trim();
                if (description.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter a description')));
                  return;
                }
                
                final String subject = '$selectedOption - Barati App';
                final String body = 'From: ${_nameController.text}\n'
                                   'Mobile: $_mobileNumber\n\n'
                                   'Type: $selectedOption\n'
                                   'Description: $description';
                
                final Uri emailUri = Uri(
                  scheme: 'mailto',
                  path: 'sushilsingh7688@gmail.com',
                  query: 'subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}',
                );

                if (await canLaunchUrl(emailUri)) {
                  await launchUrl(emailUri);
                  if (mounted) Navigator.pop(context);
                } else {
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not launch email client')));
                }
              },
              child: const Text('Submit'),
            ),
          ],
        ),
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
    final availableRoles = _getRolesForGender(_selectedGender ?? 'Other');

    if (_isLoading) {
      return const BaratiLoader(isFullScreen: true);
    }

    return PopScope(
      canPop: widget.isEditMode,
      onPopInvoked: (didPop) {
        if (didPop) return;
        if (!widget.isEditMode) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please complete your profile to continue')),
          );
        }
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBodyBehindAppBar: true,
        appBar: null,
        body: Stack(
          children: [
            _buildPageBackground(),
            SingleChildScrollView(
              padding: const EdgeInsets.only(top: 60, left: 24.0, right: 24.0, bottom: 24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 10), // Safe space for status bar
                  Center(
                    child: Stack(
                      children: [
                        CircleAvatar(
                          radius: 60,
                          backgroundColor: theme.colorScheme.primary.withOpacity(0.1),
                          backgroundImage: _base64Image != null && _base64Image!.startsWith('http')
                            ? NetworkImage(_base64Image!) as ImageProvider
                            : _base64Image != null 
                              ? MemoryImage(base64Decode(_base64Image!)) 
                              : null,
                          child: _base64Image == null 
                            ? Icon(Icons.person, size: 60, color: theme.colorScheme.primary)
                            : null,
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: InkWell(
                            onTap: _pickImage,
                            child: CircleAvatar(
                              radius: 20,
                              backgroundColor: theme.colorScheme.primary,
                              child: const Icon(Icons.camera_alt, size: 20, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: Text(
                      widget.isEditMode ? 'Edit Profile' : 'Create Your Profile',
                      style: GoogleFonts.playfairDisplay(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.black87),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.grey[100],
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.phone_android, size: 16, color: Colors.grey),
                          const SizedBox(width: 8),
                          Text(
                            _mobileNumber,
                            style: GoogleFonts.montserrat(color: Colors.grey[600], fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.lock_outline, size: 14, color: Colors.grey),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),
                  _buildLabel('Full Name'),
                  _buildTextField(controller: _nameController, hint: 'e.g. Rahul Sharma', icon: Icons.person_outline),
                  const SizedBox(height: 20),
                  _buildLabel('Country / State / City'),
                  CSCPickerPlus(
                    showStates: true,
                    showCities: true,
                    flagState: CountryFlag.DISABLE,
                    cityLanguage: CityLanguage.native,
                    countryStateLanguage: CountryStateLanguage.englishOrNative,
                    dropdownDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: Colors.grey[50],
                      border: Border.all(color: Colors.grey[200]!),
                    ),
                    disabledDropdownDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: Colors.grey[100],
                      border: Border.all(color: Colors.grey[200]!),
                    ),
                    selectedItemStyle: GoogleFonts.montserrat(fontSize: 14, color: Colors.black),
                    dropdownHeadingStyle: GoogleFonts.montserrat(fontSize: 16, fontWeight: FontWeight.bold),
                    dropdownItemStyle: GoogleFonts.montserrat(fontSize: 14),
                    dropdownDialogRadius: 20,
                    searchBarRadius: 20,
                    countryDropdownLabel: 'Country',
                    stateDropdownLabel: 'State',
                    cityDropdownLabel: 'City',
                    currentCountry: _selectedCountry,
                    currentState: _selectedState,
                    currentCity: _selectedCity,
                    onCountryChanged: (value) {
                      setState(() => _selectedCountry = value);
                    },
                    onStateChanged: (value) {
                      setState(() {
                        _selectedState = value ?? '';
                        _stateController.text = _selectedState!;
                      });
                    },
                    onCityChanged: (value) {
                      setState(() {
                        _selectedCity = value ?? '';
                        _cityController.text = _selectedCity!;
                      });
                    },
                  ),
                  const SizedBox(height: 20),
                  _buildLabel('Employment Sector'),
                  _buildSectorSelector(),
                  if (_selectedSector != 'Select Sector') ...[
                    const SizedBox(height: 20),
                    _buildLabel('Profession'),
                    _buildProfessionSelector(),
                    if (_isCustomProfession) ...[
                      const SizedBox(height: 12),
                      _buildTextField(
                        controller: _professionController, 
                        hint: 'Enter your specific profession', 
                        icon: Icons.edit_note,
                        onChanged: (val) => setState(() {}),
                      ),
                    ],
                  ],
                  const SizedBox(height: 20),
                  _buildLabel('Education'),
                  _buildEducationSection(),
                  const SizedBox(height: 20),
                  _buildLabel('Languages Spoken'),
                  _buildLanguageAutocomplete(),
                  const SizedBox(height: 20),
                  _buildLabel('Gender'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      'Male',
                      'Female',
                    ].map((g) => _buildGenderChip(g)).toList(),
                  ),
                  const SizedBox(height: 20),
                  _buildLabel('Marital Status'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      'Single',
                      'Married',
                      'Separated',
                      'Divorced',
                      'Widowed'
                    ].map((s) => ChoiceChip(
                      label: Text(s),
                      selected: _selectedMaritalStatus == s,
                      onSelected: (val) {
                        if (val) setState(() => _selectedMaritalStatus = s);
                      },
                      selectedColor: theme.colorScheme.primary.withOpacity(0.2),
                      labelStyle: GoogleFonts.montserrat(
                        color: _selectedMaritalStatus == s ? theme.colorScheme.primary : Colors.black,
                        fontWeight: _selectedMaritalStatus == s ? FontWeight.bold : FontWeight.normal,
                      ),
                    )).toList(),
                  ),
                  const SizedBox(height: 20),
                  _buildLabel('Date of Birth'),
                  TextFormField(
                    controller: _dobController,
                    readOnly: true,
                    onTap: _selectDate,
                    decoration: InputDecoration(
                      hintText: 'Select your date of birth',
                      hintStyle: GoogleFonts.montserrat(fontSize: 14, color: Colors.grey),
                      prefixIcon: const Icon(Icons.calendar_today, size: 20),
                      suffixIcon: _selectedDOB != null 
                        ? Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            child: Text(
                              'Age: $_age',
                              style: GoogleFonts.montserrat(
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          )
                        : null,
                      filled: true,
                      fillColor: Colors.grey[50],
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: Colors.grey[200]!),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: Colors.grey[200]!),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _buildLabel('Roles You Can Play'),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey[200]!),
                    ),
                    child: ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: availableRoles.length,
                      itemBuilder: (context, index) {
                        final role = availableRoles[index];
                        return CheckboxListTile(
                          title: Text(role, style: GoogleFonts.montserrat(fontSize: 14)),
                          value: _selectedRoles.contains(role),
                          onChanged: (val) {
                            setState(() {
                              if (val == true) {
                                _selectedRoles.add(role);
                              } else {
                                _selectedRoles.remove(role);
                              }
                            });
                          },
                          activeColor: theme.colorScheme.primary,
                          dense: true,
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 20),
                  _buildLabel('Short Bio'),
                  _buildTextField(
                    controller: _bioController,
                    hint: 'Tell us a bit about yourself...',
                    maxLines: 3,
                    icon: Icons.notes,
                  ),
                  const SizedBox(height: 40),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      onPressed: _saveProfile,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: theme.colorScheme.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      child: Text(widget.isEditMode ? 'Update Profile' : 'Complete Profile', 
                        style: GoogleFonts.montserrat(fontSize: 18, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  if (widget.isEditMode) ...[
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: OutlinedButton(
                        onPressed: _deleteProfile,
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.red),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        child: Text('Delete Profile', 
                          style: GoogleFonts.montserrat(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.red)),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Center(
                    child: TextButton.icon(
                      onPressed: _showDeveloperConnectDialog,
                      icon: const Icon(Icons.support_agent, color: Colors.blue),
                      label: Text('Connect to Developer', 
                        style: GoogleFonts.montserrat(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.blue)),
                    ),
                  ),
                ],
              ),
            ),
            // Floating Back Button
            if (Navigator.of(context).canPop())
              Positioned(
                top: 40,
                left: 20,
                child: IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new, color: Colors.black87),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            // Floating Logout Button (if in edit mode)
            if (widget.isEditMode)
              Positioned(
                top: 40,
                right: 20,
                child: IconButton(
                  icon: const Icon(Icons.logout, color: Colors.black87),
                  onPressed: () async {
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.remove('isLoggedIn');
                    if (!mounted) return;
                    Navigator.of(context).pushNamedAndRemoveUntil('/auth', (route) => false);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  int _calculateAge(DateTime birthDate) {
    DateTime today = DateTime.now();
    int age = today.year - birthDate.year;
    int month1 = today.month;
    int month2 = birthDate.month;
    if (month2 > month1) {
      age--;
    } else if (month1 == month2) {
      int day1 = today.day;
      int day2 = birthDate.day;
      if (day2 > day1) {
        age--;
      }
    }
    return age;
  }

  Future<void> _selectDate() async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _selectedDOB ?? DateTime(now.year - 25),
      firstDate: DateTime(now.year - 100),
      lastDate: now,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: Theme.of(context).colorScheme.primary,
              onPrimary: Colors.white,
              onSurface: Colors.black,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null && picked != _selectedDOB) {
      setState(() {
        _selectedDOB = picked;
        _age = _calculateAge(picked);
        _dobController.text = DateFormat('dd/MM/yyyy').format(picked);
      });
    }
  }

  Widget _buildLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: RichText(
        text: TextSpan(
          text: label,
          style: GoogleFonts.montserrat(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black),
          children: [
            TextSpan(
              text: ' *',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller, 
    required String hint, 
    int maxLines = 1,
    IconData? icon,
    FocusNode? focusNode,
    Function(String)? onChanged,
    bool enabled = true,
  }) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      maxLines: maxLines,
      onChanged: onChanged,
      enabled: enabled,
      style: GoogleFonts.montserrat(fontSize: 14, color: enabled ? Colors.black87 : Colors.grey),
      decoration: InputDecoration(
        prefixIcon: icon != null ? Icon(icon, color: Colors.grey) : null,
        hintText: hint,
        hintStyle: GoogleFonts.montserrat(color: Colors.grey),
        filled: true,
        fillColor: enabled ? Colors.grey[50] : Colors.grey[100],
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.grey[300]!),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.grey[200]!),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.grey[100]!),
        ),
      ),
    );
  }

  Widget _buildGenderChip(String gender) {
    final isSelected = _selectedGender == gender;
    return ChoiceChip(
      label: Text(gender),
      selected: isSelected,
      onSelected: (val) {
        if (val) {
          setState(() {
            _selectedGender = gender;
            // Clear roles that are no longer valid for the new gender
            _selectedRoles = _selectedRoles.where((label) {
              final role = FamilyRoleHelper.fromLabel(label);
              return role.isValidForGender(gender);
            }).toList();
          });
        }
      },
      selectedColor: Theme.of(context).colorScheme.primary.withOpacity(0.2),
      labelStyle: GoogleFonts.montserrat(
        color: isSelected ? Theme.of(context).colorScheme.primary : Colors.black,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
      ),
    );
  }

  Widget _buildSectorSelector() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedSector,
          isExpanded: true,
          icon: const Icon(Icons.arrow_drop_down, color: Colors.grey),
          items: _professionsBySector.keys.map((String sector) {
            return DropdownMenuItem<String>(
              value: sector,
              child: Text(sector, style: GoogleFonts.montserrat(fontSize: 14)),
            );
          }).toList(),
          onChanged: (String? newValue) {
            if (newValue != null) {
              setState(() {
                _selectedSector = newValue;
                _professionController.clear();
                _isCustomProfession = (newValue == 'Other' || newValue == 'Retired' || newValue == 'Home Maker');
                if (newValue == 'Retired') _professionController.text = 'Retired';
                if (newValue == 'Home Maker') _professionController.text = 'Home Maker';
              });
            }
          },
        ),
      ),
    );
  }

  Widget _buildProfessionSelector() {
    final professions = _professionsBySector[_selectedSector] ?? [];
    if (professions.isEmpty || _selectedSector == 'Retired' || _selectedSector == 'Home Maker') {
       return const SizedBox.shrink();
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: professions.map((p) {
        final isSelected = (_professionController.text.toLowerCase() == p.toLowerCase() && !_isCustomProfession) || (p == 'Other' && _isCustomProfession);
        return ChoiceChip(
          showCheckmark: false,
          label: Text(p, style: GoogleFonts.montserrat(fontSize: 12)),
          selected: isSelected,
          onSelected: (val) {
            if (val) {
              setState(() {
                if (p == 'Other') {
                  _isCustomProfession = true;
                  _professionController.clear();
                } else {
                  _isCustomProfession = false;
                  _professionController.text = p;
                }
              });
            }
          },
          selectedColor: Theme.of(context).colorScheme.primary.withOpacity(0.2),
          labelStyle: GoogleFonts.montserrat(
            color: isSelected ? Theme.of(context).colorScheme.primary : Colors.black87,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        );
      }).toList(),
    );
  }

  Widget _buildEducationSection() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: Colors.grey[50],
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey[200]!),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _selectedEducationLevel,
              isExpanded: true,
              icon: const Icon(Icons.arrow_drop_down, color: Colors.grey),
              items: _educationLevels.map((String level) {
                return DropdownMenuItem<String>(
                  value: level,
                  child: Text(level, style: GoogleFonts.montserrat(fontSize: 14)),
                );
              }).toList(),
              onChanged: (String? newValue) {
                if (newValue != null) {
                  setState(() {
                    _selectedEducationLevel = newValue;
                    if (newValue == 'Other') {
                      _educationController.text = _customEducationLevelController.text;
                    } else if (_degreesByLevel.containsKey(newValue)) {
                      _selectedDegree = 'Select Degree';
                      _educationController.text = '$_selectedEducationLevel ($_selectedDegree)';
                    } else {
                      _educationController.text = newValue;
                    }
                  });
                }
              },
            ),
          ),
        ),
        if (_selectedEducationLevel == 'Other') ...[
          const SizedBox(height: 12),
          _buildTextField(
            controller: _customEducationLevelController, 
            hint: 'Enter your education level', 
            icon: Icons.school_outlined,
            onChanged: (val) {
              setState(() {
                _educationController.text = val;
              });
            },
          ),
        ],
        if (_selectedEducationLevel != 'Select Education' && _degreesByLevel.containsKey(_selectedEducationLevel)) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.grey[50],
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey[200]!),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedDegree == 'Select Degree' ? null : _selectedDegree,
                hint: Text('Select Degree', style: GoogleFonts.montserrat(fontSize: 14)),
                isExpanded: true,
                items: _degreesByLevel[_selectedEducationLevel]!.map((String degree) {
                  return DropdownMenuItem<String>(
                    value: degree,
                    child: Text(degree, style: GoogleFonts.montserrat(fontSize: 14)),
                  );
                }).toList(),
                onChanged: (String? newValue) {
                  if (newValue != null) {
                    setState(() {
                      _selectedDegree = newValue;
                      if (newValue == 'Other') {
                        _educationController.text = '$_selectedEducationLevel (${_customDegreeController.text})';
                      } else {
                        _educationController.text = '$_selectedEducationLevel ($_selectedDegree)';
                      }
                    });
                  }
                },
              ),
            ),
          ),
          if (_selectedDegree == 'Other') ...[
            const SizedBox(height: 12),
            _buildTextField(
              controller: _customDegreeController, 
              hint: 'Enter your specific degree', 
              icon: Icons.history_edu_outlined,
              onChanged: (val) {
                setState(() {
                  _educationController.text = '$_selectedEducationLevel ($val)';
                });
              },
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildLanguageAutocomplete() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Autocomplete<String>(
          optionsBuilder: (TextEditingValue textEditingValue) {
            if (textEditingValue.text == '') {
              return const Iterable<String>.empty();
            }
            return _indianLanguages.where((String option) {
              return option.toLowerCase().contains(textEditingValue.text.toLowerCase());
            });
          },
          onSelected: (String selection) {
            if (!_selectedLanguages.contains(selection)) {
              setState(() {
                _selectedLanguages.add(selection);
              });
            }
          },
          fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) {
            if (_selectedLanguages.isNotEmpty && controller.text.isNotEmpty && _selectedLanguages.contains(controller.text)) {
              WidgetsBinding.instance.addPostFrameCallback((_) => controller.clear());
            }
            return _buildTextField(
              controller: controller,
              focusNode: focusNode,
              hint: 'Search languages (e.g. Hindi)...',
              icon: Icons.translate,
            );
          },
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: _selectedLanguages.map((lang) => Chip(
            label: Text(lang, style: GoogleFonts.montserrat(fontSize: 12)),
            onDeleted: () {
              setState(() {
                _selectedLanguages.remove(lang);
              });
            },
            deleteIcon: const Icon(Icons.close, size: 14),
            backgroundColor: Theme.of(context).colorScheme.primary.withOpacity(0.1),
            side: BorderSide.none,
          )).toList(),
        ),
      ],
    );
  }
}
