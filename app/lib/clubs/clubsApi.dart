// ignore_for_file: file_names
import '../api/apiClient.dart';
import '../auth/authSession.dart';
import 'clubModels.dart';

class ClubsApi{
  ClubsApi(this.session);
  final AuthSession session;

  Future<ClubBatch<ClubInvitation>> invitations(String clubID,{String after=''}) async{
    final path=Uri(path:'v1/clubs/${Uri.encodeComponent(clubID)}/invitations',
      queryParameters:{'limit':'50',if(after.isNotEmpty)'after':after});
    final data=await session.request('GET',path.toString());
    return _parse(()=>ClubBatch((data['invitations'] as List).map((item)=>
      ClubInvitation.fromJson(item as Map<String,dynamic>)).toList(),data['next_cursor'] as String));
  }

  Future<({ClubInvitation invitation,String url})> createInvitation(String clubID) async{
    final data=await session.request('POST','v1/clubs/${Uri.encodeComponent(clubID)}/invitations',body:{});
    return _parse(()=>(invitation:ClubInvitation.fromJson(data['invitation'] as Map<String,dynamic>),url:data['url'] as String));
  }

  Future<void> revokeInvitation(String clubID,String id) async{
    await session.request('DELETE','v1/clubs/${Uri.encodeComponent(clubID)}/invitations/${Uri.encodeComponent(id)}');
  }

  Future<InvitationPreview> previewInvitation(String token) async{
    final data=await session.request('POST','v1/invitations/preview',body:{'token':token});
    return _parse(()=>InvitationPreview.fromJson(data['invitation'] as Map<String,dynamic>));
  }

  Future<Club> acceptInvitation(String token) async{
    final data=await session.request('POST','v1/invitations/accept',body:{'token':token});
    return _parse(()=>Club.fromJson(data['club'] as Map<String,dynamic>));
  }

  Future<void> removeBroadcaster(String clubID,String userID) async{
    await session.request('DELETE','v1/clubs/${Uri.encodeComponent(clubID)}/broadcasters/${Uri.encodeComponent(userID)}');
  }

  T _parse<T>(T Function() parse){
    try{return parse();}
    catch(_){throw const ApiFailure('server_error');}
  }

  Future<ClubBatch<Club>> clubs({bool global=false,String after=''}) async{
    final path=Uri(path:global?'v1/admin/clubs':'v1/clubs',
      queryParameters:{'limit':'50',if(after.isNotEmpty)'after':after});
    final data=await session.request('GET',path.toString());
    return _parse(()=>ClubBatch((data['clubs'] as List).map((item)=>
      Club.fromJson(item as Map<String,dynamic>)).toList(),data['next_cursor'] as String));
  }

  Future<Club> club(String id) async{
    final data=await session.request('GET','v1/clubs/${Uri.encodeComponent(id)}');
    return _parse(()=>Club.fromJson(data['club'] as Map<String,dynamic>));
  }

  Future<ClubBatch<ClubMember>> members(String clubID,{String after=''}) async{
    final path=Uri(path:'v1/clubs/${Uri.encodeComponent(clubID)}/members',
      queryParameters:{'limit':'50',if(after.isNotEmpty)'after':after});
    final data=await session.request('GET',path.toString());
    return _parse(()=>ClubBatch((data['members'] as List).map((item)=>
      ClubMember.fromJson(item as Map<String,dynamic>)).toList(),data['next_cursor'] as String));
  }

  Future<List<ClubUser>> users(String email) async{
    final path=Uri(path:'v1/admin/users',queryParameters:{'email':email.trim()});
    final data=await session.request('GET',path.toString());
    return _parse(()=>(data['users'] as List).map((item)=>
      ClubUser.fromJson(item as Map<String,dynamic>)).toList());
  }

  Future<Club> create(String name,String adminID) async{
    final data=await session.request('POST','v1/admin/clubs',body:{
      'name':name.trim(),'admin_user_id':adminID,
    });
    return _parse(()=>Club.fromJson(data['club'] as Map<String,dynamic>));
  }

  Future<Club> update(String clubID,{String? name,bool? active}) async{
    final data=await session.request('PATCH','v1/admin/clubs/${Uri.encodeComponent(clubID)}',body:{
      'name':?name?.trim(),'is_active':?active,
    });
    return _parse(()=>Club.fromJson(data['club'] as Map<String,dynamic>));
  }

  Future<void> setMember(String clubID,String userID,ClubPermissions permissions) async{
    await session.request('PUT',
      'v1/admin/clubs/${Uri.encodeComponent(clubID)}/members/${Uri.encodeComponent(userID)}',
      body:permissions.toJson());
  }

  Future<void> removeMember(String clubID,String userID) async{
    await session.request('DELETE',
      'v1/admin/clubs/${Uri.encodeComponent(clubID)}/members/${Uri.encodeComponent(userID)}');
  }
}
