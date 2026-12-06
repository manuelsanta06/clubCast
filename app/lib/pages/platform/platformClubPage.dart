// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../api/apiClient.dart';
import '../../clubs/clubModels.dart';
import '../../clubs/clubsApi.dart';
import '../../theme/appTheme.dart';
import '../auth/authWidgets.dart';
import '../clubs/clubPage.dart';
import '../clubs/clubWidgets.dart';
import '../clubs/membersPage.dart';
import 'memberEditorPage.dart';

class PlatformClubPage extends StatefulWidget{
  const PlatformClubPage({super.key,required this.api,required this.initial,
    required this.onPlatform,required this.onClubs});
  final ClubsApi api;
  final Club initial;
  final Future<void> Function() onPlatform;
  final VoidCallback onClubs;
  @override
  State<PlatformClubPage> createState()=>_PlatformClubPageState();
}

class _PlatformClubPageState extends State<PlatformClubPage> with WidgetsBindingObserver{
  Club? club;
  ApiFailure? error;
  bool busy=false;
  int generation=0;

  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);load();}
  @override
  void dispose(){WidgetsBinding.instance.removeObserver(this);super.dispose();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed && !busy && ModalRoute.of(context)?.isCurrent==true)load();
  }

  Future<void> load() async{
    final ticket=++generation;
    setState((){club=null;error=null;});
    try{
      final result=await widget.api.club(widget.initial.id);
      if(mounted && ticket==generation)setState(()=>club=result);
    }on ApiFailure catch(failure){if(mounted && ticket==generation)setState(()=>error=failure);}
  }

  Future<void> activation(bool active) async{
    final l10n=AppLocalizations.of(context)!;
    if(!await clubConfirm(context,active?l10n.platformActivateTitle:l10n.platformDeactivateTitle,
      active?l10n.platformActivateMessage:l10n.platformDeactivateMessage,
      active?l10n.platformActivate:l10n.platformDeactivate)){return;}
    if(!mounted)return;
    setState((){busy=true;error=null;});
    try{
      final result=await widget.api.update(widget.initial.id,active:active);
      if(mounted)setState(()=>club=result);
    }on ApiFailure catch(failure){if(mounted)setState(()=>error=failure);}
    finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> rename() async{
    final result=await showDialog<Club>(context:context,useRootNavigator:false,builder:(_)=>_RenameClubDialog(
      api:widget.api,club:club!,
    ));
    if(mounted && result!=null)setState(()=>club=result);
  }

  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    final current=club;
    final global=widget.api.session.account?.isSuperadmin==true;
    return PopScope(canPop:!busy,child:Scaffold(appBar:AppBar(
      title:Text(l10n.platformManageClub),actions:[
        IconButton(onPressed:busy?null:load,tooltip:l10n.clubRefresh,icon:const Icon(Icons.refresh)),
      ]),body:ClubBody(child:!global?ClubMessage(title:l10n.clubForbidden):
      current==null?error==null?const Center(child:CircularProgressIndicator()):
        ClubMessage(title:l10n.clubLoadFailed,error:error,onRetry:load):
      ListView(padding:const EdgeInsets.all(AppTheme.gutter),children:[
        Semantics(header:true,child:Text(current.name,style:AppTheme.title)),
        Align(alignment:Alignment.centerLeft,child:TextButton(
          onPressed:busy?null:rename,child:Text(l10n.platformRenameClub))),
        const SizedBox(height:AppTheme.fieldGap),
        SwitchListTile(contentPadding:EdgeInsets.zero,title:Text(l10n.platformClubEnabled),
          subtitle:Text(current.isActive?l10n.clubActive:l10n.clubInactive),
          value:current.isActive,onChanged:busy?null:activation),
        if(busy)const LinearProgressIndicator(),
        AuthError(error),
        const SizedBox(height:AppTheme.gutter),
        ListTile(contentPadding:EdgeInsets.zero,title:Text(l10n.clubMembersAndPermissions),
          trailing:const Icon(Icons.chevron_right),onTap:busy?null:() async{
            await Navigator.of(context).push(MaterialPageRoute(
              settings:RouteSettings(name:'/platform/clubs/${current.id}/members'),
              builder:(_)=>MembersPage(api:widget.api,club:current,managing:true),
            ));
            if(mounted)load();
          }),
        ListTile(contentPadding:EdgeInsets.zero,title:Text(l10n.platformMyPermissions),
          subtitle:Text(clubRole(l10n,current.membership)),trailing:const Icon(Icons.chevron_right),
          onTap:busy?null:() async{
            final account=widget.api.session.account;
            if(account==null)return;
            await Navigator.of(context).push(MaterialPageRoute(
              settings:RouteSettings(name:'/platform/clubs/${current.id}/permission'),fullscreenDialog:true,
              builder:(_)=>MemberEditorPage(api:widget.api,club:current,user:ClubUser.fromAccount(account),
                permissions:current.membership),
            ));
            if(mounted)load();
          }),
        const SizedBox(height:AppTheme.sectionGap),
        OutlinedButton.icon(onPressed:busy?null:() async{
          await Navigator.of(context).push(MaterialPageRoute(
            settings:RouteSettings(name:'/clubs/${current.id}'),builder:(_)=>ClubPage(
              api:widget.api,initial:current,onSwitch:widget.onClubs,onPlatform:widget.onPlatform,
              onManage:() async{Navigator.of(context).pop();},
            ),
          ));
          if(mounted)load();
        },icon:const Icon(Icons.open_in_new),label:Text(l10n.platformViewClub)),
      ]),
    )));
  }
}

class _RenameClubDialog extends StatefulWidget{
  const _RenameClubDialog({required this.api,required this.club});
  final ClubsApi api;
  final Club club;
  @override
  State<_RenameClubDialog> createState()=>_RenameClubDialogState();
}

class _RenameClubDialogState extends State<_RenameClubDialog>{
  late final name=TextEditingController(text:widget.club.name);
  final form=GlobalKey<FormState>();
  bool busy=false;
  ApiFailure? error;

  Future<void> save() async{
    if(busy || !form.currentState!.validate())return;
    setState((){busy=true;error=null;});
    try{
      final club=await widget.api.update(widget.club.id,name:name.text);
      if(mounted)Navigator.of(context).pop(club);
    }on ApiFailure catch(failure){if(mounted)setState(()=>error=failure);}
    finally{if(mounted)setState(()=>busy=false);}
  }

  @override
  void dispose(){name.dispose();super.dispose();}
  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    return PopScope(canPop:!busy,child:AlertDialog(
      title:Text(l10n.platformRenameClub),content:SingleChildScrollView(child:Form(key:form,
        child:Column(mainAxisSize:MainAxisSize.min,children:[
          TextFormField(controller:name,autofocus:true,enabled:!busy,
            textCapitalization:TextCapitalization.words,textInputAction:TextInputAction.done,
            onTapOutside:(_)=>FocusManager.instance.primaryFocus?.unfocus(),
            decoration:InputDecoration(labelText:l10n.clubName),validator:(value)=>clubNameError(l10n,value),
            onFieldSubmitted:(_)=>save()),
          const SizedBox(height:12),AuthError(error),
        ]),
      )),actions:[
        TextButton(onPressed:busy?null:()=>Navigator.pop(context),child:Text(l10n.cancel)),
        TextButton(onPressed:busy?null:save,child:Text(busy?l10n.authWorking:l10n.clubSave)),
      ],
    ));
  }
}
