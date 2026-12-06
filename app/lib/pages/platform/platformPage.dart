// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../clubs/clubModels.dart';
import '../../clubs/clubsApi.dart';
import '../clubs/clubPagedList.dart';
import '../clubs/clubWidgets.dart';
import 'createClubPage.dart';
import 'platformClubPage.dart';

class PlatformPage extends StatefulWidget{
  const PlatformPage({super.key,required this.api,required this.onPlatform,required this.onClubs});
  final ClubsApi api;
  final Future<void> Function() onPlatform;
  final VoidCallback onClubs;
  @override
  State<PlatformPage> createState()=>_PlatformPageState();
}

class _PlatformPageState extends State<PlatformPage> with WidgetsBindingObserver{
  final list=GlobalKey<ClubPagedListState<Club>>();
  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);}
  @override
  void dispose(){WidgetsBinding.instance.removeObserver(this);super.dispose();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed && ModalRoute.of(context)?.isCurrent==true)list.currentState?.reload();
  }

  Future<void> open(Club club) async{
    await Navigator.of(context).push(MaterialPageRoute(
      settings:RouteSettings(name:'/platform/clubs/${club.id}'),builder:(_)=>PlatformClubPage(
        api:widget.api,initial:club,onPlatform:widget.onPlatform,onClubs:widget.onClubs),
    ));
    if(mounted)list.currentState?.reload();
  }

  Future<void> create() async{
    final club=await Navigator.of(context).push<Club>(MaterialPageRoute(
      settings:const RouteSettings(name:'/platform/new'),fullscreenDialog:true,
      builder:(_)=>CreateClubPage(api:widget.api),
    ));
    if(!mounted || club==null)return;
    list.currentState?.reload();
    await open(club);
  }

  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    final global=widget.api.session.account?.isSuperadmin==true;
    return Scaffold(appBar:AppBar(title:Text(l10n.platformPageTitle),actions:[
      IconButton(onPressed:()=>list.currentState?.reload(),tooltip:l10n.clubRefresh,icon:const Icon(Icons.refresh)),
      if(global)IconButton(onPressed:create,tooltip:l10n.platformCreateClub,icon:const Icon(Icons.add)),
      ClubAccountMenu(session:widget.api.session),
    ]),body:ClubBody(child:!global?ClubMessage(title:l10n.clubForbidden):
      ClubPagedList<Club>(key:list,fetch:(after)=>widget.api.clubs(global:true,after:after),
        errorTitle:l10n.clubListLoadFailed,
        empty:ClubMessage(title:l10n.platformNoClubs,message:l10n.platformNoClubsMessage),
        itemBuilder:(club)=>ClubRow(club:club,onTap:()=>open(club),global:true),
      ),
    ));
  }
}
