// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../api/apiClient.dart';
import '../../clubs/clubModels.dart';
import '../../clubs/clubsApi.dart';
import '../../theme/appTheme.dart';
import '../platform/accountPickerPage.dart';
import '../platform/memberEditorPage.dart';
import 'clubPagedList.dart';
import 'clubWidgets.dart';
import 'invitationsPage.dart';

class MembersPage extends StatefulWidget{
  const MembersPage({super.key,required this.api,required this.club,this.managing=false});
  final ClubsApi api;
  final Club club;
  final bool managing;
  @override
  State<MembersPage> createState()=>_MembersPageState();
}

class _MembersPageState extends State<MembersPage> with WidgetsBindingObserver{
  final list=GlobalKey<ClubPagedListState<ClubMember>>();
  bool busy=false;
  bool get canEdit=>widget.managing && widget.api.session.account?.isSuperadmin==true;

  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);}
  @override
  void dispose(){WidgetsBinding.instance.removeObserver(this);super.dispose();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed && ModalRoute.of(context)?.isCurrent==true)list.currentState?.reload();
  }

  Future<void> edit(ClubUser user,ClubPermissions? permissions) async{
    final changed=await Navigator.of(context).push<bool>(MaterialPageRoute(
      settings:RouteSettings(name:'/platform/clubs/${widget.club.id}/permission'),fullscreenDialog:true,
      builder:(_)=>MemberEditorPage(api:widget.api,club:widget.club,user:user,permissions:permissions),
    ));
    if(mounted && changed==true)await list.currentState?.reload();
  }

  Future<void> add() async{
    final user=await Navigator.of(context).push<ClubUser>(MaterialPageRoute(
      settings:const RouteSettings(name:'/platform/account-picker'),builder:(_)=>AccountPickerPage(api:widget.api),
    ));
    if(!mounted || user==null)return;
    setState(()=>busy=true);
    try{
      // An existing member may be beyond the visible page. Preserve its current
      // flags in the editor rather than opening an empty permission selection.
      ClubPermissions? permissions;
      var after='';
      final cursors=<String>{};
      do{
        final batch=await widget.api.members(widget.club.id,after:after);
        if(!mounted)return;
        for(final member in batch.items){if(member.user.id==user.id)permissions=member.permissions;}
        if(permissions!=null || batch.nextCursor.isEmpty)break;
        if(!cursors.add(batch.nextCursor))throw const ApiFailure('server_error');
        after=batch.nextCursor;
      }while(true);
      if(mounted)await edit(user,permissions);
    }on ApiFailure catch(error){if(mounted)clubFailure(context,error);}
    finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> removeBroadcasting(ClubMember member) async{
    final l10n=AppLocalizations.of(context)!;
    if(!await clubConfirm(context,l10n.invitationRemoveBroadcasterTitle,
      l10n.invitationRemoveBroadcasterMessage(member.user.name),l10n.invitationRemoveBroadcaster)){return;}
    if(!mounted)return;
    setState(()=>busy=true);
    try{
      await widget.api.removeBroadcaster(widget.club.id,member.user.id);
      if(mounted)list.currentState?.reload();
    }on ApiFailure catch(error){if(mounted)clubFailure(context,error);}
    finally{if(mounted)setState(()=>busy=false);}
  }

  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    return Scaffold(appBar:AppBar(title:Text(l10n.clubMembers),actions:[
      IconButton(onPressed:busy?null:()=>list.currentState?.reload(),tooltip:l10n.clubRefresh,icon:const Icon(Icons.refresh)),
      if(canEdit)IconButton(onPressed:busy?null:add,tooltip:l10n.clubAddMember,icon:const Icon(Icons.person_add_outlined)),
    ]),body:ClubBody(child:Column(children:[
      Padding(padding:const EdgeInsets.all(AppTheme.gutter),child:Align(alignment:Alignment.centerLeft,
        child:Text(widget.club.name,style:AppTheme.heading))),
      if(widget.club.isActive || canEdit)Padding(padding:const EdgeInsets.symmetric(horizontal:AppTheme.gutter),
        child:Align(alignment:Alignment.centerLeft,child:TextButton.icon(
          onPressed:busy?null:() async{
            await Navigator.of(context).push(MaterialPageRoute(builder:(_)=>InvitationsPage(api:widget.api,club:widget.club)));
            if(mounted)list.currentState?.reload();
          },icon:const Icon(Icons.link),label:Text(l10n.invitationListTitle)),
        )),
      if(busy)const LinearProgressIndicator(),
      Expanded(child:ClubPagedList<ClubMember>(key:list,
        fetch:(after)=>widget.api.members(widget.club.id,after:after),
        errorTitle:l10n.clubMembersLoadFailed,
        empty:ClubMessage(title:l10n.clubMembersEmpty),
        itemBuilder:(member)=>ListTile(
          contentPadding:const EdgeInsets.symmetric(horizontal:AppTheme.gutter,vertical:8),
          title:Text(member.user.name),
          subtitle:Text('${member.user.email}\n${clubMethod(l10n,member.user.authMethod)} · ${clubRole(l10n,member.permissions)}'),
          isThreeLine:true,trailing:canEdit?const Icon(Icons.edit_outlined):
            member.permissions.canBroadcast && widget.club.isActive?IconButton(
              onPressed:busy?null:()=>removeBroadcasting(member),tooltip:l10n.invitationRemoveBroadcaster,
              icon:const Icon(Icons.person_remove_outlined)):null,
          onTap:canEdit && !busy?()=>edit(member.user,member.permissions):null,
        ),
      )),
    ])));
  }
}
