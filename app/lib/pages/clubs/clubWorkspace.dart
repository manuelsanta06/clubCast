// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../api/apiClient.dart';
import '../../auth/authModels.dart';
import '../../auth/authSession.dart';
import '../../clubs/clubModels.dart';
import '../../clubs/clubsApi.dart';
import '../../clubs/clubPreferences.dart';
import '../../clubs/invitationLinks.dart';
import '../../theme/appTheme.dart';
import '../auth/authWidgets.dart';
import '../platform/platformClubPage.dart';
import '../platform/platformPage.dart';
import 'clubPage.dart';
import 'clubPagedList.dart';
import 'clubWidgets.dart';
import 'noClubsPage.dart';
import 'acceptInvitationPage.dart';

class ClubWorkspace extends StatefulWidget{
  const ClubWorkspace({super.key,required this.session,required this.account,this.preferences,this.invitations});
  final AuthSession session;
  final Account account;
  final ClubPreferences? preferences;
  final InvitationLinks? invitations;
  @override
  State<ClubWorkspace> createState()=>_ClubWorkspaceState();
}

class _ClubWorkspaceState extends State<ClubWorkspace> with WidgetsBindingObserver{
  final navigator=GlobalKey<NavigatorState>();
  final root=GlobalKey<_OwnClubsPageState>();
  late final api=ClubsApi(widget.session);
  late final preferences=widget.preferences??ClubPreferences(widget.session.api.baseUrl,widget.account.id);
  bool platformOpen=false;

  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);widget.invitations?.addListener(joined);}
  @override
  void dispose(){widget.invitations?.removeListener(joined);WidgetsBinding.instance.removeObserver(this);super.dispose();}

  void joined(){
    final id=widget.invitations?.joinedClub;
    if(id==null)return;
    widget.invitations!.joinedClub=null;
    WidgetsBinding.instance.addPostFrameCallback((_) async{
      if(!mounted)return;
      clubs();
      root.currentState?.list.currentState?.reload();
      try{
        final club=await api.club(id);
        if(mounted)await root.currentState?.open(club);
      }on ApiFailure catch(error){if(mounted && root.currentContext!=null)clubFailure(root.currentContext!,error);}
    });
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed)refreshAccount();
  }
  Future<void> refreshAccount() async{
    final wasSuperadmin=widget.session.account?.isSuperadmin==true;
    try{
      await widget.session.refreshAccount();
      if(mounted && wasSuperadmin && widget.session.account?.isSuperadmin==false){
        navigator.currentState?.popUntil((route)=>route.isFirst);
      }
    }on ApiFailure{
      // The visible data page reports connectivity failures; 401 clears auth.
    }
  }

  void clubs()=>navigator.currentState?.popUntil((route)=>route.isFirst);

  Future<void> platform() async{
    if(widget.session.account?.isSuperadmin!=true)return;
    if(platformOpen){
      navigator.currentState?.popUntil((route)=>route.settings.name=='/platform' || route.isFirst);
      return;
    }
    platformOpen=true;
    try{
      await navigator.currentState?.push(MaterialPageRoute(
        settings:const RouteSettings(name:'/platform'),
        builder:(_)=>PlatformPage(api:api,onPlatform:platform,onClubs:clubs),
      ));
    }finally{platformOpen=false;}
  }

  @override
  Widget build(BuildContext context)=>NavigatorPopHandler<Object?>(
    onPopWithResult:(_)=>navigator.currentState?.maybePop(),
    child:Navigator(key:navigator,onGenerateRoute:(_)=>MaterialPageRoute(
      settings:const RouteSettings(name:'/clubs'),builder:(_)=>_OwnClubsPage(
        key:root,api:api,account:widget.account,preferences:preferences,invitations:widget.invitations,
        onPlatform:platform,onClubs:clubs),
    )),
  );
}

class _OwnClubsPage extends StatefulWidget{
  const _OwnClubsPage({super.key,required this.api,required this.account,required this.preferences,
    required this.onPlatform,required this.onClubs,this.invitations});
  final ClubsApi api;
  final Account account;
  final ClubPreferences preferences;
  final InvitationLinks? invitations;
  final Future<void> Function() onPlatform;
  final VoidCallback onClubs;
  @override
  State<_OwnClubsPage> createState()=>_OwnClubsPageState();
}

class _OwnClubsPageState extends State<_OwnClubsPage> with WidgetsBindingObserver{
  final list=GlobalKey<ClubPagedListState<Club>>();
  bool initialHandled=false;
  bool navigated=false;
  bool loggingOut=false;
  ApiFailure? logoutError;
  Account get account=>widget.api.session.account??widget.account;

  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);}
  @override
  void dispose(){WidgetsBinding.instance.removeObserver(this);super.dispose();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed && ModalRoute.of(context)?.isCurrent==true)list.currentState?.reload();
  }

  Future<void> initialClub(ClubBatch<Club> batch) async{
    if(initialHandled)return;
    initialHandled=true;
    if(widget.invitations?.token!=null)return;
    final saved=await widget.preferences.read();
    if(!mounted || navigated || ModalRoute.of(context)?.isCurrent!=true)return;
    Club? selected;
    if(saved!=null){
      try{
        final fresh=await widget.api.club(saved);
        if(fresh.membership!=null){selected=fresh;}
        else{await widget.preferences.save(null);}
      }on ApiFailure catch(error){
        if(error.status==404){await widget.preferences.save(null);}else{return;}
      }
    }
    if(selected==null && batch.items.length==1 && batch.nextCursor.isEmpty)selected=batch.items.first;
    if(!mounted || navigated || ModalRoute.of(context)?.isCurrent!=true || selected==null)return;
    await open(selected);
  }

  Future<void> remember(Club club) async{
    if(club.membership==null)return;
    final saved=await widget.preferences.save(club.id);
    if(mounted && !saved){
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(AppLocalizations.of(context)!.clubSelectionNotSaved)));
    }
  }

  Future<void> open(Club club) async{
    if(navigated && ModalRoute.of(context)?.isCurrent!=true)return;
    navigated=true;
    await Navigator.of(context).push(MaterialPageRoute(
      settings:RouteSettings(name:'/clubs/${club.id}'),builder:(_)=>ClubPage(
        api:widget.api,initial:club,onSwitch:widget.onClubs,onPlatform:widget.onPlatform,
        onValidated:remember,onManage:() async{
          await Navigator.of(context).push(MaterialPageRoute(
            settings:RouteSettings(name:'/platform/clubs/${club.id}'),
            builder:(_)=>PlatformClubPage(api:widget.api,initial:club,
              onPlatform:widget.onPlatform,onClubs:widget.onClubs),
          ));
        },
      ),
    ));
    if(mounted)list.currentState?.reload();
  }

  Future<void> platform() async{
    await widget.onPlatform();
    if(mounted)list.currentState?.reload();
  }

  Future<void> pasteInvitation() async{
    final links=widget.invitations;
    if(links==null)return;
    await Navigator.of(context).push<void>(MaterialPageRoute(
      settings:const RouteSettings(name:'/invitation/paste'),
      builder:(_)=>AcceptInvitationPage(api:widget.api,links:links),
    ));
  }

  Future<void> logout() async{
    if(loggingOut)return;
    setState((){loggingOut=true;logoutError=null;});
    try{await widget.api.session.logout();}
    on ApiFailure catch(error){if(mounted)setState(()=>logoutError=error);}
    finally{if(mounted)setState(()=>loggingOut=false);}
  }

  @override
  Widget build(BuildContext context)=>ListenableBuilder(listenable:widget.api.session,builder:(context,_){
    final l10n=AppLocalizations.of(context)!;
    return Scaffold(appBar:AppBar(title:Text(l10n.clubMyClubs),actions:[
      if(widget.invitations!=null)IconButton(onPressed:pasteInvitation,
        tooltip:l10n.invitationPaste,icon:const Icon(Icons.add_link)),
      IconButton(onPressed:()=>list.currentState?.reload(),tooltip:l10n.clubRefresh,icon:const Icon(Icons.refresh)),
      if(account.isSuperadmin)IconButton(onPressed:platform,
        tooltip:l10n.platformTitle,icon:const Icon(Icons.admin_panel_settings_outlined)),
    ]),body:ClubBody(child:Column(children:[
      Expanded(child:ClubPagedList<Club>(key:list,fetch:(after)=>widget.api.clubs(after:after),
        onLoaded:initialClub,errorTitle:l10n.clubListLoadFailed,
        empty:NoClubsContent(account:account,onPlatform:platform),itemBuilder:(club)=>ClubRow(club:club,onTap:()=>open(club)),
      )),
      Padding(padding:const EdgeInsets.all(AppTheme.gutter),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          AuthError(logoutError),
          Align(alignment:Alignment.centerLeft,child:TextButton.icon(
            onPressed:loggingOut?null:logout,icon:const Icon(Icons.logout),
            label:Text(loggingOut?l10n.authLoggingOut:l10n.authLogout),
          )),
        ],
      )),
    ])));
  });
}
