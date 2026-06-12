import 'package:flutter/material.dart';

enum UserRole {
  host,
  baratiMember, // Someone willing to play a relative role
}

enum FamilyRole {
  father,
  mother,
  grandfather,
  grandmother,
  elderBrother,
  youngerBrother,
  elderSister,
  youngerSister,
  maternalUncle,
  paternalUncle,
  maternalAunt,
  paternalAunt,
  nephew,
  niece,
  paternalCousin,
  maternalCousin,
  sisterHusband,
  brotherWife,
  friend,
  colleague,
  neighbor,
  bestMan,
  maidOfHonor,
  other,
}

extension FamilyRoleExtension on FamilyRole {
  String toLabel() {
    String name = this.name;
    String label = name.replaceAllMapped(RegExp(r'([A-Z])'), (match) => ' ${match.group(1)}').toLowerCase();
    if (label.startsWith('ex ')) {
      label = 'Ex-${label.substring(3)}';
    }
    return label[0].toUpperCase() + label.substring(1);
  }

  bool isValidForGender(String gender) {
    if (this == FamilyRole.other) return true;
    final fixedGender = EventRole.getFixedGender(this);
    if (fixedGender == null) return true; // Flexible roles
    
    // Determine the user's identification for role mapping
    if (gender == 'Male' || gender == 'Transgender man') {
      return fixedGender == 'Male';
    } else if (gender == 'Female' || gender == 'Transgender woman') {
      return fixedGender == 'Female';
    }
    
    // For non-binary, genderqueer, etc., allow all roles
    return true;
  }
}

class FamilyRoleHelper {
  static FamilyRole fromLabel(String label) {
    return FamilyRole.values.firstWhere(
      (e) => e.toLabel().toLowerCase() == label.toLowerCase(),
      orElse: () => FamilyRole.other,
    );
  }
}

enum EventType {
  marriage,
  haldi,
  mehndi,
  sangeet,
  reception,
  engagement,
  other,
}

class BaratiUser {
  final String id;
  final String name;
  final int age;
  final String gender;
  final UserRole userRole;
  final List<FamilyRole> possibleRoles;
  final String bio;
  final String? profileImageUrl;
  final String city;
  final String state;
  final String country;
  final String sector;
  final String profession;
  final String education;
  final List<String> languages;
  final String maritalStatus;
  final DateTime? dateOfBirth;

  BaratiUser({
    required this.id,
    required this.name,
    required this.age,
    required this.gender,
    required this.userRole,
    this.possibleRoles = const [],
    required this.bio,
    this.profileImageUrl,
    this.city = '',
    this.state = '',
    this.country = 'India',
    this.sector = '',
    this.profession = '',
    this.education = '',
    this.languages = const [],
    this.maritalStatus = 'Single',
    this.dateOfBirth,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'age': age,
    'gender': gender,
    'userRole': userRole.index,
    'possibleRoles': possibleRoles.map((r) => r.index).toList(),
    'bio': bio,
    'profileImageUrl': profileImageUrl,
    'city': city,
    'state': state,
    'country': country,
    'sector': sector,
    'profession': profession,
    'education': education,
    'languages': languages,
    'maritalStatus': maritalStatus,
    'dateOfBirth': dateOfBirth?.toUtc().toIso8601String(),
  };

  factory BaratiUser.fromJson(Map<String, dynamic> json) => BaratiUser(
    id: json['id'],
    name: json['name'],
    age: json['age'],
    gender: json['gender'],
    userRole: (json['user_role'] ?? json['userRole']) != null && (json['user_role'] ?? json['userRole']) < UserRole.values.length 
        ? UserRole.values[json['user_role'] ?? json['userRole']] 
        : UserRole.baratiMember,
    possibleRoles: (json['possible_roles'] ?? json['possibleRoles'] as List? ?? []).map((r) {
      int index = r as int;
      return index < FamilyRole.values.length ? FamilyRole.values[index] : FamilyRole.other;
    }).toList(),
    bio: json['bio'] ?? '',
    profileImageUrl: json['profile_image_url'] ?? json['profileImageUrl'],
    city: json['city'] ?? '',
    state: json['state'] ?? '',
    country: json['country'] ?? 'India',
    sector: json['sector'] ?? '',
    profession: json['profession'] ?? '',
    education: json['education'] ?? '',
    languages: List<String>.from(json['languages'] ?? []),
    maritalStatus: json['marital_status'] ?? json['maritalStatus'] ?? 'Single',
    dateOfBirth: (json['dob'] ?? json['dateOfBirth']) != null ? DateTime.parse(json['dob'] ?? json['dateOfBirth']).toLocal() : null,
  );
}

class EventRole {
  final FamilyRole role;
  final String description;
  final String gender; // 'Male', 'Female', 'Any'
  final String forWhom; // 'Bride Side', 'Groom Side', 'Other'
  final int? minAge;
  final int? maxAge;

  EventRole({
    required this.role,
    this.description = '',
    this.gender = 'Male',
    this.forWhom = 'Other',
    this.minAge,
    this.maxAge,
  });

  Map<String, dynamic> toJson() => {
    'role': role.index,
    'description': description,
    'gender': gender,
    'forWhom': forWhom,
    'minAge': minAge,
    'maxAge': maxAge,
  };

  factory EventRole.fromJson(Map<String, dynamic> json) {
    int roleIndex = json['role'] ?? FamilyRole.other.index;
    return EventRole(
      role: roleIndex < FamilyRole.values.length ? FamilyRole.values[roleIndex] : FamilyRole.other,
      description: json['description'] ?? '',
      gender: json['gender'] ?? 'Male',
      forWhom: (json['for_whom'] ?? json['forWhom']) ?? 'Other',
      minAge: json['min_age'] ?? json['minAge'],
      maxAge: json['max_age'] ?? json['maxAge'],
    );
  }
  
  static bool matchGender(String userGender, String requiredGender) {
    if (requiredGender == 'Any') return true;
    return userGender == requiredGender;
  }

  static String? getFixedGender(FamilyRole role) {
    switch (role) {
      case FamilyRole.father:
      case FamilyRole.grandfather:
      case FamilyRole.elderBrother:
      case FamilyRole.youngerBrother:
      case FamilyRole.maternalUncle:
      case FamilyRole.paternalUncle:
      case FamilyRole.nephew:
      case FamilyRole.sisterHusband:
      case FamilyRole.bestMan:
        return 'Male';
      case FamilyRole.mother:
      case FamilyRole.grandmother:
      case FamilyRole.elderSister:
      case FamilyRole.youngerSister:
      case FamilyRole.maternalAunt:
      case FamilyRole.paternalAunt:
      case FamilyRole.niece:
      case FamilyRole.brotherWife:
      case FamilyRole.maidOfHonor:
        return 'Female';
      default:
        return null;
    }
  }
}

class BaratiEvent {
  final String id;
  final String hostId; // User ID of Bride/Groom
  final String title;
  final String description;
  final DateTime date;
  final String location;
  final EventType eventType;
  final List<EventRole> neededRoles;
  final List<String> approvedMemberIds;
  final String imageUrl;
  final String city;
  final String state;
  final String country;

  BaratiEvent({
    required this.id,
    required this.hostId,
    required this.title,
    required this.description,
    required this.date,
    required this.location,
    required this.eventType,
    required this.neededRoles,
    required this.imageUrl,
    required this.city,
    required this.state,
    required this.country,
    this.approvedMemberIds = const [],
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'hostId': hostId,
    'title': title,
    'description': description,
    'date': date.toUtc().toIso8601String(),
    'location': location,
    'eventType': eventType.index,
    'neededRoles': neededRoles.map((r) => r.toJson()).toList(),
    'approvedMemberIds': approvedMemberIds,
    'imageUrl': imageUrl,
    'city': city,
    'state': state,
    'country': country,
  };

  factory BaratiEvent.fromJson(Map<String, dynamic> json) => BaratiEvent(
    id: json['id'],
    hostId: json['host_id'] ?? json['hostId'],
    title: json['title'],
    description: json['description'],
    date: DateTime.parse((json['date'] ?? json['event_date']).toString().endsWith('Z') || (json['date'] ?? json['event_date']).toString().contains('+') || (json['date'] ?? json['event_date']).toString().contains(RegExp(r'-\d{2}:\d{2}$')) ? (json['date'] ?? json['event_date']) : '${json['date'] ?? json['event_date']}Z').toLocal(),
    location: json['location'],
    eventType: (json['event_type'] ?? json['eventType'] ?? 0) < EventType.values.length 
        ? EventType.values[json['event_type'] ?? json['eventType'] ?? 0] 
        : EventType.other,
    neededRoles: ((json['needed_roles'] ?? json['neededRoles'] ?? []) as List)
        .map((r) {
          if (r is int) {
            return EventRole(
              role: r < FamilyRole.values.length ? FamilyRole.values[r] : FamilyRole.other, 
              description: '', 
              gender: 'Male',
              forWhom: 'Other',
              minAge: null,
              maxAge: null,
            );
          }
          return EventRole.fromJson(r as Map<String, dynamic>);
        })
        .toList(),
    approvedMemberIds: List<String>.from(json['approved_member_ids'] ?? json['approvedMemberIds'] ?? []),
    imageUrl: (json['image_url'] ?? json['imageUrl'] != null && ((json['image_url'] ?? json['imageUrl']).toString().startsWith('assets/') || (json['image_url'] ?? json['imageUrl']).toString().startsWith('/9j/'))) 
        ? (json['image_url'] ?? json['imageUrl'])
        : 'assets/images/${((json['event_type'] ?? json['eventType'] ?? 0) < EventType.values.length ? EventType.values[json['event_type'] ?? json['eventType'] ?? 0] : EventType.other).name}.jpg',
    city: json['city'] ?? '',
    state: json['state'] ?? '',
    country: json['country'] ?? 'India',
  );
}

enum ApplicationStatus { pending, approved, declined, withdrawn, invitationPending, invitationAccepted, invitationDeclined }

class RoleApplication {
  final String id;
  final String eventId;
  final String applicantId;
  final FamilyRole appliedRole;
  final String message;
  final bool isApproved;
  final ApplicationStatus status;
  final bool isInvitation;
   final double? userRating; // Guest's rating of the event
  final double? hostRating; // Host's rating of the guest
  final String? userComment; // Guest's comment about the event
  final String? hostComment; // Host's comment about the guest
  final DateTime? createdAt;

  RoleApplication({
    required this.id,
    required this.eventId,
    required this.applicantId,
    required this.appliedRole,
    this.message = '',
    this.isApproved = false,
    this.status = ApplicationStatus.pending,
    this.isInvitation = false,
    this.userRating,
    this.hostRating,
    this.userComment,
    this.hostComment,
    this.createdAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'eventId': eventId,
    'applicantId': applicantId,
    'appliedRole': appliedRole.index,
    'message': message,
    'isApproved': isApproved,
    'status': status.index,
    'isInvitation': isInvitation,
    'userRating': userRating,
    'hostRating': hostRating,
    'userComment': userComment,
    'hostComment': hostComment,
    'created_at': createdAt?.toUtc().toIso8601String(),
  };

  factory RoleApplication.fromJson(Map<String, dynamic> json) => RoleApplication(
    id: json['id'],
    eventId: json['eventId'],
    applicantId: json['applicantId'],
    appliedRole: (json['appliedRole'] ?? 0) < FamilyRole.values.length 
        ? FamilyRole.values[json['appliedRole']] 
        : FamilyRole.other,
    message: json['message'] ?? '',
    isApproved: json['isApproved'] ?? false,
    status: (json['status'] ?? 0) < ApplicationStatus.values.length 
        ? ApplicationStatus.values[json['status'] ?? 0] 
        : ApplicationStatus.pending,
    isInvitation: json['isInvitation'] ?? false,
    userRating: json['userRating']?.toDouble(),
    hostRating: json['hostRating']?.toDouble(),
    userComment: json['userComment'],
    hostComment: json['hostComment'],
    createdAt: json['created_at'] != null ? DateTime.parse(json['created_at'].toString().endsWith('Z') || json['created_at'].toString().contains('+') || json['created_at'].toString().contains(RegExp(r'-\d{2}:\d{2}$')) ? json['created_at'] : '${json['created_at']}Z').toLocal() : null,
  );
}
