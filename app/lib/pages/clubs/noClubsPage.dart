// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../api/apiClient.dart';
import '../../auth/authSession.dart';
import '../../auth/authModels.dart';
import '../../theme/appTheme.dart';
import '../auth/authWidgets.dart';

class NoClubsPage extends StatefulWidget{
  const NoClubsPage({super.key,required this.session,required this.account});
  final AuthSession session;
  final Account account;
  @override
  State<NoClubsPage> createState()=>_NoClubsPageState();
}

class _NoClubsPageState extends State<NoClubsPage>{
  bool busy=false;
  ApiFailure? error;

  Future<void> logout() async{
    if(busy)return;
    setState((){busy=true;error=null;});
    try{await widget.session.logout();}
    on ApiFailure catch(failure){if(mounted)setState(()=>error=failure);}
    finally{if(mounted)setState(()=>busy=false);}
  }

  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    final account=widget.account;
    return Scaffold(body:SafeArea(child:Column(children:[
      Expanded(child:Center(child:SingleChildScrollView(
        padding:const EdgeInsets.all(AppTheme.gutter),
        child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:AppTheme.contentWidth),
          child:Column(mainAxisSize:MainAxisSize.min,children:[
            Semantics(header:true,child:Text(l10n.authNoClubsTitle,
              style:AppTheme.title,textAlign:TextAlign.center)),
            const SizedBox(height:AppTheme.fieldGap),
            Text(l10n.authNoClubsDescription,style:AppTheme.body.copyWith(color:AppTheme.muted),
              textAlign:TextAlign.center),
            const SizedBox(height:AppTheme.sectionGap),
            Text(account.displayName,style:AppTheme.heading,textAlign:TextAlign.center),
            const SizedBox(height:4),
            Text(account.email,style:AppTheme.secondary,textAlign:TextAlign.center),
          ]),
        ),
      ))),
      Padding(padding:const EdgeInsets.all(AppTheme.gutter),child:Column(
        crossAxisAlignment:CrossAxisAlignment.start,children:[
          AuthError(error),
          Align(alignment:Alignment.centerLeft,child:TextButton.icon(
            onPressed:busy?null:logout,icon:const Icon(Icons.logout,size:20),
            label:Text(busy?l10n.authLoggingOut:l10n.authLogout),
          )),
        ],
      )),
    ])));
  }
}
