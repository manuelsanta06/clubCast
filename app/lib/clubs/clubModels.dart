// ignore_for_file: file_names
import '../auth/authModels.dart';

class ClubPermissions{
  const ClubPermissions({required this.isAdmin,required this.canBroadcast});
  final bool isAdmin;
  final bool canBroadcast;
  factory ClubPermissions.fromJson(Map<String,dynamic> json)=>ClubPermissions(
    isAdmin:json['is_admin'] as bool,canBroadcast:json['can_broadcast'] as bool,
  );
  Map<String,Object?> toJson()=>{'is_admin':isAdmin,'can_broadcast':canBroadcast};
}

class Club{
  const Club({required this.id,required this.name,required this.isActive,this.membership});
  final String id;
  final String name;
  final bool isActive;
  final ClubPermissions? membership;
  factory Club.fromJson(Map<String,dynamic> json)=>Club(
    id:json['id'] as String,name:json['name'] as String,isActive:json['is_active'] as bool,
    membership:json['membership']==null?null:
      ClubPermissions.fromJson(json['membership'] as Map<String,dynamic>),
  );
}

class ClubUser{
  const ClubUser({required this.id,required this.name,required this.email,required this.authMethod});
  final String id;
  final String name;
  final String email;
  final String authMethod;
  factory ClubUser.fromJson(Map<String,dynamic> json)=>ClubUser(
    id:json['id'] as String,name:json['display_name'] as String,
    email:json['email'] as String,authMethod:json['auth_method'] as String,
  );
  factory ClubUser.fromAccount(Account account)=>ClubUser(
    id:account.id,name:account.displayName,email:account.email,authMethod:account.authMethod,
  );
}

class ClubMember{
  const ClubMember({required this.user,required this.permissions});
  final ClubUser user;
  final ClubPermissions permissions;
  factory ClubMember.fromJson(Map<String,dynamic> json)=>ClubMember(
    user:ClubUser.fromJson({...json,'id':json['user_id']}),
    permissions:ClubPermissions.fromJson(json),
  );
}

class ClubBatch<T>{
  const ClubBatch(this.items,this.nextCursor);
  final List<T> items;
  final String nextCursor;
}

class ClubInvitation{
  const ClubInvitation({required this.id,required this.expiresAt,required this.status});
  final String id;
  final DateTime expiresAt;
  final String status;
  factory ClubInvitation.fromJson(Map<String,dynamic> json)=>ClubInvitation(
    id:json['id'] as String,expiresAt:DateTime.parse(json['expires_at'] as String),status:json['status'] as String);
}

class InvitationPreview{
  const InvitationPreview({required this.clubID,required this.clubName,required this.expiresAt});
  final String clubID;
  final String clubName;
  final DateTime expiresAt;
  factory InvitationPreview.fromJson(Map<String,dynamic> json)=>InvitationPreview(
    clubID:json['club_id'] as String,clubName:json['club_name'] as String,
    expiresAt:DateTime.parse(json['expires_at'] as String));
}
