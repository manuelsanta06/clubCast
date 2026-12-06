// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../api/apiClient.dart';
import '../../clubs/clubModels.dart';
import '../../clubs/clubsApi.dart';
import '../../theme/appTheme.dart';
import '../auth/authWidgets.dart';
import '../clubs/clubWidgets.dart';

class MemberEditorPage extends StatefulWidget{
  const MemberEditorPage({super.key,required this.api,required this.club,
    required this.user,this.permissions});
  final ClubsApi api;
  final Club club;
  final ClubUser user;
  final ClubPermissions? permissions;
  @override
  State<MemberEditorPage> createState()=>_MemberEditorPageState();
}

class _MemberEditorPageState extends State<MemberEditorPage>{
  late bool admin=widget.permissions?.isAdmin??false;
  late bool broadcaster=widget.permissions?.canBroadcast??false;
  bool busy=false;
  ApiFailure? error;
  bool get dirty=>admin!=(widget.permissions?.isAdmin??false) ||
    broadcaster!=(widget.permissions?.canBroadcast??false);

  Future<void> save() async{
    if(busy || (!admin && !broadcaster))return;
    setState((){busy=true;error=null;});
    try{
      await widget.api.setMember(widget.club.id,widget.user.id,
        ClubPermissions(isAdmin:admin,canBroadcast:broadcaster));
      if(mounted)Navigator.of(context).pop(true);
    }on ApiFailure catch(failure){if(mounted)setState(()=>error=failure);}
    finally{if(mounted)setState(()=>busy=false);}
  }

  Future<void> remove() async{
    final l10n=AppLocalizations.of(context)!;
    if(!await clubConfirm(context,l10n.clubRemoveMemberTitle,
      l10n.clubRemoveMemberMessage(widget.user.name,widget.club.name),l10n.clubRemoveMember)){return;}
    if(!mounted)return;
    setState((){busy=true;error=null;});
    try{
      await widget.api.removeMember(widget.club.id,widget.user.id);
      if(mounted)Navigator.of(context).pop(true);
    }on ApiFailure catch(failure){if(mounted)setState(()=>error=failure);}
    finally{if(mounted)setState(()=>busy=false);}
  }

  Widget permission(String title,String hint,bool value,ValueChanged<bool> onChanged){
    if(MediaQuery.textScalerOf(context).scale(16)<=24){
      return SwitchListTile(contentPadding:EdgeInsets.zero,title:Text(title),
        subtitle:Text(hint),value:value,onChanged:busy?null:onChanged);
    }
    return MergeSemantics(child:Padding(padding:const EdgeInsets.symmetric(vertical:AppTheme.fieldGap),child:
      Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(title,style:AppTheme.body),
        const SizedBox(height:8),
        Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Expanded(child:Text(hint,style:AppTheme.secondary)),
          const SizedBox(width:8),
          Switch(value:value,onChanged:busy?null:onChanged),
        ]),
      ]),
    ));
  }

  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    return ClubEditorFrame(title:l10n.clubEditPermissions,busy:busy,dirty:dirty,
      child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Text(widget.club.name,style:AppTheme.secondary),
        const SizedBox(height:AppTheme.fieldGap),
        Text(widget.user.name,style:AppTheme.heading),
        Text(widget.user.email,style:AppTheme.secondary),
        Text(clubMethod(l10n,widget.user.authMethod),style:AppTheme.secondary),
        const SizedBox(height:AppTheme.gutter),
        permission(l10n.clubAdminRole,l10n.clubAdminPermissionHint,admin,
          (value)=>setState(()=>admin=value)),
        permission(l10n.clubBroadcasterRole,l10n.clubBroadcasterPermissionHint,broadcaster,
          (value)=>setState(()=>broadcaster=value)),
        const SizedBox(height:AppTheme.gutter),
        if(!admin && !broadcaster)Padding(padding:const EdgeInsets.only(bottom:AppTheme.fieldGap),
          child:Text(l10n.clubChoosePermission,style:AppTheme.secondary)),
        AuthError(error),
        AuthButton(label:l10n.clubSave,busy:busy,onPressed:admin || broadcaster?save:null),
        if(widget.permissions!=null)...[
          const SizedBox(height:AppTheme.fieldGap),
          TextButton(onPressed:busy?null:remove,style:TextButton.styleFrom(foregroundColor:AppTheme.danger),
            child:Text(l10n.clubRemoveMember)),
        ],
      ]),
    );
  }
}
