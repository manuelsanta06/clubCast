// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../auth/authModels.dart';
import '../../theme/appTheme.dart';

class NoClubsContent extends StatelessWidget{
  const NoClubsContent({super.key,required this.account,this.onPlatform});
  final Account account;
  final VoidCallback? onPlatform;
  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    return Center(child:SingleChildScrollView(padding:const EdgeInsets.all(AppTheme.gutter),
      child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:AppTheme.contentWidth),
        child:Column(mainAxisSize:MainAxisSize.min,children:[
          Semantics(header:true,child:Text(l10n.authNoClubsTitle,style:AppTheme.title,textAlign:TextAlign.center)),
          const SizedBox(height:AppTheme.fieldGap),
          Text(account.isSuperadmin?l10n.platformNoMembershipHint:l10n.authNoClubsDescription,style:AppTheme.body.copyWith(color:AppTheme.muted),textAlign:TextAlign.center),
          const SizedBox(height:AppTheme.sectionGap),
          Text(account.displayName,style:AppTheme.heading,textAlign:TextAlign.center),
          const SizedBox(height:4),
          Text(account.email,style:AppTheme.secondary,textAlign:TextAlign.center),
          if(account.isSuperadmin && onPlatform!=null)...[
            const SizedBox(height:AppTheme.gutter),
            OutlinedButton(onPressed:onPlatform,child:Text(l10n.platformManageClubs)),
          ],
        ]),
      ),
    ));
  }
}
