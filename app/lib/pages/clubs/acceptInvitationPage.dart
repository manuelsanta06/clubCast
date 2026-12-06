// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import 'package:intl/intl.dart';
import '../../api/apiClient.dart';
import '../../clubs/clubsApi.dart';
import '../../clubs/clubModels.dart';
import '../../clubs/invitationLinks.dart';
import '../../theme/appTheme.dart';
import '../auth/authWidgets.dart';
import 'clubWidgets.dart';

class AcceptInvitationPage extends StatefulWidget{
  const AcceptInvitationPage({super.key,required this.api,required this.links,this.token});
  final ClubsApi api;
  final InvitationLinks links;
  final String? token;
  @override
  State<AcceptInvitationPage> createState()=>_AcceptInvitationPageState();
}

class _AcceptInvitationPageState extends State<AcceptInvitationPage>{
  final input=TextEditingController();
  InvitationPreview? invitation;
  ApiFailure? error;
  bool busy=false;
  String? token;

  @override
  void initState(){super.initState();token=widget.token;if(token!=null)preview();}
  @override
  void dispose(){input.dispose();super.dispose();}

  Future<void> preview() async{
    if(busy)return;
    setState((){busy=true;error=null;});
    try{
      if(widget.token==null){
        // Pasted links enter the same persistent/authenticated flow as OS links.
        widget.links.receive(input.text);
        Navigator.of(context).pop();
        return;
      }
      token=widget.token;
      final value=await widget.api.previewInvitation(token!);
      if(mounted)setState(()=>invitation=value);
    }on ApiFailure catch(failure){if(mounted)setState(()=>error=failure);}
    finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> accept() async{
    if(busy || token==null)return;
    setState((){busy=true;error=null;});
    try{
      final club=await widget.api.acceptInvitation(token!);
      if(!mounted)return;
      widget.links.clear(token!,clubID:club.id);
    }on ApiFailure catch(failure){if(mounted)setState(()=>error=failure);}
    finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> changeAccount() async{
    if(busy)return;
    setState((){busy=true;error=null;});
    final links=widget.links;
    final session=widget.api.session;
    await links.persist();
    if(!mounted)return;
    try{await session.logout();}
    on ApiFailure catch(failure){if(mounted)setState(()=>error=failure);}
    finally{if(mounted)setState(()=>busy=false);}
  }

  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    final current=invitation;
    final account=widget.api.session.account;
    return ClubEditorFrame(title:l10n.invitationTitle,busy:busy,dirty:false,
      child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        if(current==null)...[
          Text(l10n.invitationPasteHint,style:AppTheme.body),
          const SizedBox(height:AppTheme.gutter),
          if(widget.token==null)TextField(controller:input,enabled:!busy,autofocus:true,
            keyboardType:TextInputType.url,autocorrect:false,enableSuggestions:false,
            textInputAction:TextInputAction.done,onSubmitted:(_)=>preview(),
            onTapOutside:(_)=>FocusManager.instance.primaryFocus?.unfocus(),
            decoration:InputDecoration(labelText:l10n.invitationLinkLabel)),
        ]else...[
          Semantics(header:true,child:Text(current.clubName,style:AppTheme.title)),
          const SizedBox(height:AppTheme.fieldGap),
          Text(l10n.invitationPermissionHint,style:AppTheme.body),
          const SizedBox(height:AppTheme.gutter),
          Text(l10n.invitationAcceptingAs,style:AppTheme.secondary),
          Text(account?.displayName??'',style:AppTheme.heading),
          Text(account?.email??'',style:AppTheme.secondary),
          Text(clubMethod(l10n,account?.authMethod??'password'),style:AppTheme.secondary),
          TextButton(onPressed:busy?null:changeAccount,child:Text(l10n.invitationChangeAccount)),
          const SizedBox(height:AppTheme.fieldGap),
          Text(l10n.invitationExpires(DateFormat.Md(l10n.localeName).add_Hm().format(current.expiresAt.toLocal())),
            style:AppTheme.secondary),
        ],
        const SizedBox(height:AppTheme.gutter),
        if(widget.links.storageFailed)Text(l10n.invitationStorageWarning,style:AppTheme.secondary),
        AuthError(error),
        AuthButton(label:current==null?l10n.invitationPreview:l10n.invitationAccept,
          busy:busy,onPressed:current==null?preview:accept),
      ]),
    );
  }
}
