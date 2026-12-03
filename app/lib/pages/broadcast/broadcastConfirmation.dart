// ignore_for_file: file_names
import 'package:app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';

enum BroadcastConfirmation{start,stop,leave}

Future<bool> confirmBroadcast(BuildContext context,BroadcastConfirmation action) async{
  final l10n=AppLocalizations.of(context)!;
  final (title,message,confirm)=switch(action){
    BroadcastConfirmation.start=>(l10n.confirmStartBroadcastTitle,
      l10n.confirmStartBroadcastMessage,l10n.startBroadcast),
    BroadcastConfirmation.stop=>(l10n.confirmStopBroadcastTitle,
      l10n.confirmStopBroadcastMessage,l10n.stopBroadcast),
    BroadcastConfirmation.leave=>(l10n.confirmLeaveBroadcastTitle,
      l10n.confirmLeaveBroadcastMessage,l10n.stopBroadcastAndLeave),
  };
  return await showDialog<bool>(
    context:context,
    barrierDismissible:false,
    builder:(context)=>Theme(
      data:ThemeData.dark().copyWith(colorScheme:ColorScheme.fromSeed(
        seedColor:const Color(0xFF7656B3),brightness:Brightness.dark,
      )),
      child:AlertDialog(
        backgroundColor:const Color(0xFF22283A),
        title:Text(title),
        content:Text(message),
        actions:[
          TextButton(autofocus:true,onPressed:()=>Navigator.of(context).pop(false),
            child:Text(l10n.cancel)),
          FilledButton(
            style:FilledButton.styleFrom(
              padding:const EdgeInsets.symmetric(horizontal:20,vertical:12),
              backgroundColor:action==BroadcastConfirmation.start
                ?const Color(0xFF7656B3):const Color(0xFFC83C42),
              foregroundColor:Colors.white,
            ),
            onPressed:()=>Navigator.of(context).pop(true),
            child:Text(confirm),
          ),
        ],
      ),
    ),
  )??false;
}
