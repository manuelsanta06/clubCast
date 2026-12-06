// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:app/l10n/app_localizations.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../../api/apiClient.dart';
import '../../clubs/clubModels.dart';
import '../../clubs/clubsApi.dart';
import '../../theme/appTheme.dart';
import 'clubPagedList.dart';
import 'clubWidgets.dart';

class InvitationsPage extends StatefulWidget{
  const InvitationsPage({super.key,required this.api,required this.club});
  final ClubsApi api;
  final Club club;
  @override
  State<InvitationsPage> createState()=>_InvitationsPageState();
}

class _InvitationsPageState extends State<InvitationsPage> with WidgetsBindingObserver{
  final list=GlobalKey<ClubPagedListState<ClubInvitation>>();
  bool busy=false;
  @override
  void initState(){super.initState();WidgetsBinding.instance.addObserver(this);}
  @override
  void dispose(){WidgetsBinding.instance.removeObserver(this);super.dispose();}
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed && !busy && ModalRoute.of(context)?.isCurrent==true)list.currentState?.reload();
  }

  Future<void> create() async{
    if(busy)return;
    setState(()=>busy=true);
    try{
      final created=await widget.api.createInvitation(widget.club.id);
      if(!mounted)return;
      list.currentState?.reload();
      setState(()=>busy=false);
      await showDialog<void>(context:context,useRootNavigator:false,builder:(_)=>_CreatedInvitation(
        url:created.url,club:widget.club.name,expires:created.invitation.expiresAt));
    }on ApiFailure catch(error){if(mounted)clubFailure(context,error);}
    finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> revoke(ClubInvitation item) async{
    final l10n=AppLocalizations.of(context)!;
    if(!await clubConfirm(context,l10n.invitationRevokeTitle,l10n.invitationRevokeMessage,l10n.invitationRevoke))return;
    if(!mounted)return;
    setState(()=>busy=true);
    try{
      await widget.api.revokeInvitation(widget.club.id,item.id);
      if(mounted)list.currentState?.reload();
    }on ApiFailure catch(error){if(mounted)clubFailure(context,error);}
    finally{if(mounted)setState(()=>busy=false);}
  }

  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    return Scaffold(appBar:AppBar(title:Text(l10n.invitationListTitle),actions:[
      IconButton(onPressed:busy?null:()=>list.currentState?.reload(),tooltip:l10n.clubRefresh,icon:const Icon(Icons.refresh)),
    ]),body:ClubBody(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Padding(padding:const EdgeInsets.all(AppTheme.gutter),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          Semantics(header:true,child:Text(widget.club.name,style:AppTheme.heading)),
          const SizedBox(height:AppTheme.fieldGap),
          Text(l10n.invitationDurationHint,style:AppTheme.secondary),
          const SizedBox(height:AppTheme.fieldGap),
          FilledButton.icon(onPressed:busy || !widget.club.isActive?null:create,
            icon:const Icon(Icons.person_add_outlined),label:Text(l10n.invitationCreate)),
        ])),
      if(busy)const LinearProgressIndicator(),
      Expanded(child:ClubPagedList<ClubInvitation>(key:list,
        fetch:(after)=>widget.api.invitations(widget.club.id,after:after),errorTitle:l10n.invitationLoadFailed,
        empty:ClubMessage(title:l10n.invitationEmpty),itemBuilder:(item){
          final status=item.status=='pending' && item.expiresAt.isBefore(DateTime.now())?'expired':item.status;
          final label=switch(status){
            'pending'=>l10n.invitationPending,'accepted'=>l10n.invitationUsed,
            'revoked'=>l10n.invitationRevoked,_=>l10n.invitationExpired,
          };
          return ListTile(contentPadding:const EdgeInsets.symmetric(horizontal:AppTheme.gutter,vertical:8),
            title:Text(label),subtitle:Text(l10n.invitationExpires(
              DateFormat.Md(l10n.localeName).add_Hm().format(item.expiresAt.toLocal()))),
            trailing:status=='pending'?IconButton(onPressed:busy?null:()=>revoke(item),
              tooltip:l10n.invitationRevoke,icon:const Icon(Icons.link_off)):null);
        },
      )),
    ])));
  }
}

class _CreatedInvitation extends StatefulWidget{
  const _CreatedInvitation({required this.url,required this.club,required this.expires});
  final String url;
  final String club;
  final DateTime expires;
  @override
  State<_CreatedInvitation> createState()=>_CreatedInvitationState();
}

class _CreatedInvitationState extends State<_CreatedInvitation>{
  String? feedback;
  bool busy=false;
  Future<void> copy() async{
    try{
      await Clipboard.setData(ClipboardData(text:widget.url));
      if(mounted)setState(()=>feedback=AppLocalizations.of(context)!.invitationCopied);
    }catch(_){if(mounted)setState(()=>feedback=AppLocalizations.of(context)!.invitationShareFailed);}
  }
  Future<void> share(BuildContext buttonContext) async{
    if(busy)return;
    setState(()=>busy=true);
    final l10n=AppLocalizations.of(context)!;
    final box=buttonContext.findRenderObject() as RenderBox?;
    try{
      await SharePlus.instance.share(ShareParams(text:l10n.invitationShareText(widget.club,widget.url),
        sharePositionOrigin:box==null?null:box.localToGlobal(Offset.zero)&box.size));
    }catch(_){if(mounted)setState(()=>feedback=l10n.invitationShareFailed);}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    return AlertDialog(title:Text(l10n.invitationCreated),content:SingleChildScrollView(child:Column(
      mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(l10n.invitationSecretHint),
        const SizedBox(height:AppTheme.fieldGap),SelectableText(widget.url),
        const SizedBox(height:AppTheme.fieldGap),
        Text(l10n.invitationExpires(DateFormat.Md(l10n.localeName).add_Hm().format(widget.expires.toLocal()))),
        if(feedback!=null)Semantics(liveRegion:true,child:Text(feedback!)),
      ])),actions:[
        TextButton(onPressed:busy?null:copy,child:Text(l10n.invitationCopy)),
        Builder(builder:(context)=>TextButton(onPressed:busy?null:()=>share(context),child:Text(l10n.invitationShare))),
        TextButton(onPressed:()=>Navigator.pop(context),child:Text(l10n.invitationClose)),
      ]);
  }
}
