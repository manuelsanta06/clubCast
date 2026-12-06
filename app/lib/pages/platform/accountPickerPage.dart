// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../api/apiClient.dart';
import '../../clubs/clubModels.dart';
import '../../clubs/clubsApi.dart';
import '../../theme/appTheme.dart';
import '../auth/authWidgets.dart';
import '../clubs/clubWidgets.dart';

class AccountPickerPage extends StatefulWidget{
  const AccountPickerPage({super.key,required this.api});
  final ClubsApi api;
  @override
  State<AccountPickerPage> createState()=>_AccountPickerPageState();
}

class _AccountPickerPageState extends State<AccountPickerPage>{
  final email=TextEditingController();
  final form=GlobalKey<FormState>();
  List<ClubUser>? users;
  ApiFailure? error;
  bool busy=false;

  Future<void> search() async{
    if(busy || !form.currentState!.validate())return;
    FocusScope.of(context).unfocus();
    setState((){busy=true;users=null;error=null;});
    try{
      final found=await widget.api.users(email.text);
      if(mounted)setState(()=>users=found);
    }on ApiFailure catch(failure){if(mounted)setState(()=>error=failure);}
    finally{if(mounted)setState(()=>busy=false);}
  }

  @override
  void dispose(){email.dispose();super.dispose();}

  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    return Scaffold(appBar:AppBar(title:Text(l10n.clubChooseAccount)),body:ClubBody(child:ListView(
      keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
      padding:const EdgeInsets.all(AppTheme.gutter),children:[
        Text(l10n.clubAccountSearchHint,style:AppTheme.secondary),
        const SizedBox(height:AppTheme.gutter),
        Form(key:form,child:TextFormField(
          controller:email,autofocus:true,enabled:!busy,
          onTapOutside:(_)=>FocusManager.instance.primaryFocus?.unfocus(),
          keyboardType:TextInputType.emailAddress,textInputAction:TextInputAction.search,
          autocorrect:false,enableSuggestions:false,
          decoration:InputDecoration(labelText:l10n.authEmail),
          validator:(value)=>value==null || value.trim().isEmpty?l10n.authRequired:null,
          onFieldSubmitted:(_)=>search(),
        )),
        const SizedBox(height:AppTheme.fieldGap),
        AuthError(error),
        AuthButton(label:l10n.clubSearchAccount,busy:busy,onPressed:search),
        const SizedBox(height:AppTheme.gutter),
        if(users!=null && users!.isEmpty)Text(l10n.clubAccountsNotFound,style:AppTheme.body),
        if(users!=null)for(final user in users!)ListTile(
          contentPadding:const EdgeInsets.symmetric(vertical:8),
          title:Text(user.name),subtitle:Text('${user.email}\n${clubMethod(l10n,user.authMethod)}'),
          isThreeLine:true,trailing:const Icon(Icons.chevron_right),
          onTap:()=>Navigator.pop(context,user),
        ),
      ],
    )));
  }
}
