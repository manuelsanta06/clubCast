// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../api/apiClient.dart';
import '../../auth/authSession.dart';
import '../../clubs/clubModels.dart';
import '../../theme/appTheme.dart';
import '../auth/authWidgets.dart';

String clubRole(AppLocalizations l10n,ClubPermissions? permissions){
  if(permissions==null)return l10n.clubNoMembership;
  if(permissions.isAdmin && permissions.canBroadcast)return l10n.clubBothRoles;
  return permissions.isAdmin?l10n.clubAdminRole:l10n.clubBroadcasterRole;
}

String clubMethod(AppLocalizations l10n,String method)=>
  method=='google'?l10n.clubGoogleAccount:l10n.clubPasswordAccount;

String? clubNameError(AppLocalizations l10n,String? value){
  final name=value?.trim()??'';
  return name.isEmpty || name.runes.length>100 || RegExp(r'[\u0000-\u001f\u007f-\u009f]').hasMatch(name)?
    l10n.clubNameRule:null;
}

class ClubBody extends StatelessWidget{
  const ClubBody({super.key,required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context)=>SafeArea(child:Align(alignment:Alignment.topCenter,
    child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:AppTheme.listWidth),child:child)));
}

class ClubMessage extends StatelessWidget{
  const ClubMessage({super.key,required this.title,this.message,this.error,this.onRetry});
  final String title;
  final String? message;
  final ApiFailure? error;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context)=>Center(child:SingleChildScrollView(
    padding:const EdgeInsets.all(AppTheme.gutter),child:Column(mainAxisSize:MainAxisSize.min,children:[
      Semantics(header:true,child:Text(title,style:AppTheme.heading,textAlign:TextAlign.center)),
      if(message!=null)...[
        const SizedBox(height:AppTheme.fieldGap),
        Text(message!,style:AppTheme.secondary,textAlign:TextAlign.center),
      ],
      if(error!=null)...[const SizedBox(height:AppTheme.fieldGap),AuthError(error)],
      if(onRetry!=null)TextButton(onPressed:onRetry,child:Text(AppLocalizations.of(context)!.retry)),
    ]),
  ));
}

class ClubRow extends StatelessWidget{
  const ClubRow({super.key,required this.club,required this.onTap,this.global=false});
  final Club club;
  final VoidCallback onTap;
  final bool global;
  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    return ListTile(
      contentPadding:const EdgeInsets.symmetric(horizontal:AppTheme.gutter,vertical:8),
      title:Text(club.name,style:AppTheme.body),
      subtitle:Text(global?(club.isActive?l10n.clubActive:l10n.clubInactive):
        '${clubRole(l10n,club.membership)}${club.isActive?'':' · ${l10n.clubInactive}'}'),
      trailing:const Icon(Icons.chevron_right),onTap:onTap,
    );
  }
}

Future<bool> clubConfirm(BuildContext context,String title,String message,String action)=>
  showDialog<bool>(context:context,useRootNavigator:false,builder:(context)=>AlertDialog(
    title:Text(title),content:Text(message),actions:[
      TextButton(onPressed:()=>Navigator.pop(context,false),child:Text(AppLocalizations.of(context)!.cancel)),
      TextButton(onPressed:()=>Navigator.pop(context,true),child:Text(action)),
    ],
  )).then((value)=>value??false);

void clubFailure(BuildContext context,ApiFailure error){
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content:Text(authError(AppLocalizations.of(context)!,error)),
  ));
}

class ClubAccountMenu extends StatefulWidget{
  const ClubAccountMenu({super.key,required this.session,this.onPlatform});
  final AuthSession session;
  final Future<void> Function()? onPlatform;
  @override
  State<ClubAccountMenu> createState()=>_ClubAccountMenuState();
}

class _ClubAccountMenuState extends State<ClubAccountMenu>{
  bool busy=false;
  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    return PopupMenuButton<String>(
      enabled:!busy,tooltip:l10n.clubAccountMenu,icon:const Icon(Icons.account_circle_outlined),
      itemBuilder:(context)=>[
        if(widget.onPlatform!=null && widget.session.account?.isSuperadmin==true)
          PopupMenuItem(value:'platform',child:Text(l10n.platformTitle)),
        PopupMenuItem(value:'logout',child:Text(l10n.authLogout)),
      ],
      onSelected:(value) async{
        if(value=='platform'){await widget.onPlatform?.call();return;}
        setState(()=>busy=true);
        try{await widget.session.logout();}
        on ApiFailure catch(error){if(context.mounted)clubFailure(context,error);}
        finally{if(mounted)setState(()=>busy=false);}
      },
    );
  }
}

class ClubEditorFrame extends StatefulWidget{
  const ClubEditorFrame({super.key,required this.title,required this.child,
    required this.busy,required this.dirty});
  final String title;
  final Widget child;
  final bool busy;
  final bool dirty;
  @override
  State<ClubEditorFrame> createState()=>_ClubEditorFrameState();
}

class _ClubEditorFrameState extends State<ClubEditorFrame>{
  bool leaving=false;
  bool asking=false;
  Future<void> back() async{
    if(widget.busy || leaving || asking)return;
    final l10n=AppLocalizations.of(context)!;
    asking=true;
    final discard=!widget.dirty || await clubConfirm(context,l10n.clubDiscardTitle,
      l10n.clubDiscardMessage,l10n.clubDiscard);
    asking=false;
    if(!discard)return;
    if(!mounted)return;
    setState(()=>leaving=true);
    WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)Navigator.of(context).pop();});
  }
  @override
  Widget build(BuildContext context)=>PopScope(
    canPop:leaving || (!widget.busy && !widget.dirty),
    onPopInvokedWithResult:(didPop,_) {if(!didPop){back();}},
    child:Scaffold(appBar:AppBar(title:Text(widget.title),leading:BackButton(onPressed:back)),
      body:ClubBody(child:SingleChildScrollView(
        keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
        padding:const EdgeInsets.all(AppTheme.gutter),child:Align(alignment:Alignment.topCenter,
          child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:AppTheme.contentWidth),
            child:widget.child)),
      )),
    ),
  );
}
