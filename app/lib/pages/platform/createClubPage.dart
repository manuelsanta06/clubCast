// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../api/apiClient.dart';
import '../../clubs/clubModels.dart';
import '../../clubs/clubsApi.dart';
import '../../theme/appTheme.dart';
import '../auth/authWidgets.dart';
import '../clubs/clubWidgets.dart';
import 'accountPickerPage.dart';

class CreateClubPage extends StatefulWidget{
  const CreateClubPage({super.key,required this.api});
  final ClubsApi api;
  @override
  State<CreateClubPage> createState()=>_CreateClubPageState();
}

class _CreateClubPageState extends State<CreateClubPage>{
  final name=TextEditingController();
  final form=GlobalKey<FormState>();
  ClubUser? admin;
  bool busy=false;
  bool dirty=false;
  ApiFailure? error;

  Future<void> chooseAdmin() async{
    final selected=await Navigator.of(context).push<ClubUser>(MaterialPageRoute(
      settings:const RouteSettings(name:'/platform/account-picker'),
      builder:(_)=>AccountPickerPage(api:widget.api),
    ));
    if(mounted && selected!=null)setState((){admin=selected;dirty=true;});
  }

  Future<void> save() async{
    if(busy || !form.currentState!.validate())return;
    if(admin==null){setState(()=>error=const ApiFailure('choose_admin'));return;}
    FocusScope.of(context).unfocus();
    setState((){busy=true;error=null;});
    try{
      final club=await widget.api.create(name.text,admin!.id);
      if(mounted)Navigator.of(context).pop(club);
    }on ApiFailure catch(failure){if(mounted)setState(()=>error=failure);}
    finally{if(mounted)setState(()=>busy=false);}
  }

  @override
  void dispose(){name.dispose();super.dispose();}

  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    return ClubEditorFrame(title:l10n.platformCreateClub,busy:busy,dirty:dirty,
      child:Form(key:form,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        TextFormField(
          controller:name,enabled:!busy,autofocus:true,textCapitalization:TextCapitalization.words,
          onTapOutside:(_)=>FocusManager.instance.primaryFocus?.unfocus(),
          textInputAction:TextInputAction.done,autocorrect:false,
          decoration:InputDecoration(labelText:l10n.clubName),
          validator:(value)=>clubNameError(l10n,value),onChanged:(_)=>setState(()=>dirty=true),
        ),
        const SizedBox(height:AppTheme.sectionGap),
        Text(l10n.platformInitialAdmin,style:AppTheme.heading),
        const SizedBox(height:8),
        Text(l10n.platformInitialAdminHint,style:AppTheme.secondary),
        const SizedBox(height:AppTheme.fieldGap),
        if(admin!=null)...[
          Text(admin!.name,style:AppTheme.body),
          Text(admin!.email,style:AppTheme.secondary),
          Text(clubMethod(l10n,admin!.authMethod),style:AppTheme.secondary),
        ],
        Align(alignment:Alignment.centerLeft,child:TextButton.icon(
          onPressed:busy?null:chooseAdmin,icon:const Icon(Icons.person_search_outlined),
          label:Text(admin==null?l10n.clubChooseAccount:l10n.clubChangeAccount),
        )),
        const SizedBox(height:AppTheme.gutter),
        AuthError(error),
        AuthButton(label:l10n.platformCreateClub,busy:busy,onPressed:save),
      ])),
    );
  }
}
