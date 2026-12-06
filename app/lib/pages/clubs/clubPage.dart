// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../api/apiClient.dart';
import '../../clubs/clubModels.dart';
import '../../clubs/clubsApi.dart';
import '../../theme/appTheme.dart';
import 'clubWidgets.dart';
import 'membersPage.dart';

class ClubPage extends StatefulWidget{
  const ClubPage({super.key,required this.api,required this.initial,required this.onSwitch,
    required this.onPlatform,required this.onManage,this.onValidated});
  final ClubsApi api;
  final Club initial;
  final VoidCallback onSwitch;
  final Future<void> Function() onPlatform;
  final Future<void> Function() onManage;
  final ValueChanged<Club>? onValidated;
  @override
  State<ClubPage> createState()=>_ClubPageState();
}

class _ClubPageState extends State<ClubPage> with WidgetsBindingObserver{
  Club? club;
  ApiFailure? error;
  int generation=0;

  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);load();}
  @override
  void dispose(){WidgetsBinding.instance.removeObserver(this);super.dispose();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed && ModalRoute.of(context)?.isCurrent==true)load();
  }

  Future<void> load() async{
    final ticket=++generation;
    setState((){club=null;error=null;});
    try{
      final value=await widget.api.club(widget.initial.id);
      if(!mounted || ticket!=generation)return;
      setState(()=>club=value);
      if(ModalRoute.of(context)?.isCurrent==true)widget.onValidated?.call(value);
    }on ApiFailure catch(failure){if(mounted && ticket==generation)setState(()=>error=failure);}
  }

  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    final current=club;
    final permissions=current?.membership;
    return Scaffold(appBar:AppBar(title:Tooltip(message:l10n.clubChangeClub,
      child:TextButton(onPressed:widget.onSwitch,child:Row(mainAxisSize:MainAxisSize.min,children:[
        Flexible(child:Text(current?.name??widget.initial.name,maxLines:1,overflow:TextOverflow.ellipsis)),
        const Icon(Icons.expand_more),
      ]))),actions:[
      IconButton(onPressed:load,tooltip:l10n.clubRefresh,icon:const Icon(Icons.refresh)),
      ClubAccountMenu(session:widget.api.session,onPlatform:() async{
        await widget.onPlatform();
        if(context.mounted && ModalRoute.of(context)?.isCurrent==true)load();
      }),
    ]),body:ClubBody(child:current==null?
      error==null?Center(child:CircularProgressIndicator(semanticsLabel:l10n.clubLoading)):
        ClubMessage(title:l10n.clubLoadFailed,error:error,onRetry:load):
      RefreshIndicator(onRefresh:load,child:ListView(physics:const AlwaysScrollableScrollPhysics(),
        padding:const EdgeInsets.all(AppTheme.gutter),children:[
          Semantics(header:true,child:Text(current.name,style:AppTheme.title)),
          const SizedBox(height:8),
          Text(clubRole(l10n,permissions),style:AppTheme.secondary),
          const SizedBox(height:AppTheme.sectionGap),
          if(!current.isActive)...[
            Text(l10n.clubInactive,style:AppTheme.heading),
            const SizedBox(height:8),
            Text(l10n.clubInactiveMessage,style:AppTheme.body),
          ]else if(permissions==null)...[
            Text(l10n.clubNoMembershipMessage,style:AppTheme.body),
          ]else...[
            Semantics(header:true,child:Text(l10n.clubMatches,style:AppTheme.heading)),
            const SizedBox(height:12),
            Text(l10n.clubNoMatches,style:AppTheme.secondary),
            if(permissions.isAdmin)...[
              const SizedBox(height:AppTheme.sectionGap),
              Semantics(header:true,child:Text(l10n.clubAdministration,style:AppTheme.heading)),
              const SizedBox(height:8),
              ListTile(contentPadding:EdgeInsets.zero,title:Text(l10n.clubMembers),
                trailing:const Icon(Icons.chevron_right),onTap:() async{
                  await Navigator.of(context).push(MaterialPageRoute(
                    settings:RouteSettings(name:'/clubs/${current.id}/members'),
                    builder:(_)=>MembersPage(api:widget.api,club:current),
                  ));
                  if(mounted)load();
                }),
            ],
          ],
          if(widget.api.session.account?.isSuperadmin==true && permissions==null)...[
            const SizedBox(height:AppTheme.gutter),
            Align(alignment:Alignment.centerLeft,child:OutlinedButton(
              onPressed:() async{await widget.onManage();if(context.mounted && ModalRoute.of(context)?.isCurrent==true)load();},
              child:Text(l10n.platformOpenManagement),
            )),
          ],
          const SizedBox(height:AppTheme.gutter),
          Align(alignment:Alignment.centerLeft,child:TextButton(
            onPressed:widget.onSwitch,child:Text(l10n.clubChangeClub))),
        ],
      )),
    ));
  }
}
