// ignore_for_file: file_names
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../api/apiClient.dart';
import '../../auth/authSession.dart';
import '../../theme/appTheme.dart';
import 'authWidgets.dart';

class VerificationPage extends StatefulWidget{
  const VerificationPage({super.key,required this.session,this.onBack});
  final AuthSession session;
  final VoidCallback? onBack;
  @override
  State<VerificationPage> createState()=>_VerificationPageState();
}

class _VerificationPageState extends State<VerificationPage>{
  final code=TextEditingController();
  final form=GlobalKey<FormState>();
  late final Timer timer;
  bool busy=false;
  bool resent=false;
  bool unusable=false;
  ApiFailure? error;

  @override
  void initState(){
    super.initState();
    timer=Timer.periodic(const Duration(seconds:1),(_){if(mounted)setState((){});});
  }

  Future<void> run(Future<void> Function() action) async{
    if(busy)return;
    FocusScope.of(context).unfocus();
    setState((){busy=true;error=null;resent=false;});
    try{await action();}
    on ApiFailure catch(failure){
      if(mounted){setState((){
        error=failure;
        unusable=unusable || failure.code=='verification_expired' ||
          failure.code=='verification_attempts_exhausted' ||
          failure.code=='email_already_verified';
      });}
    }finally{
      if(mounted)setState(()=>busy=false);
    }
  }

  Future<void> confirm() async{
    if(busy || !form.currentState!.validate())return;
    await run(() async{
      await widget.session.confirm(code.text);
      TextInput.finishAutofillContext();
      code.clear();
    });
  }

  @override
  void dispose(){timer.cancel();code.dispose();super.dispose();}

  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    final pending=widget.session.challenge;
    final email=pending?.email??widget.session.account?.email??'';
    final expired=pending!=null && !pending.expiresAt.isAfter(DateTime.now());
    final restart=expired || unusable;
    final cooldown=pending==null?0:
      (pending.resendAt.difference(DateTime.now()).inMilliseconds/1000).ceil().clamp(0,86400);
    return AuthLayout(title:l10n.authVerifyTitle,description:pending==null?l10n.authVerifyPendingDescription(email):l10n.authVerifyDescription(email),
      onBack:widget.onBack,busy:busy,
      footer:pending!=null && !restart?AuthButton(label:l10n.authVerify,busy:busy,onPressed:confirm):null,
      child:Column(
        crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          if(pending!=null && !restart)...[
            AutofillGroup(child:Form(key:form,child:TextFormField(
              onTapOutside:(_)=>FocusManager.instance.primaryFocus?.unfocus(),
              controller:code,enabled:!busy,autofocus:true,
              keyboardType:TextInputType.number,textInputAction:TextInputAction.done,
              autofillHints:const [AutofillHints.oneTimeCode],autocorrect:false,
              inputFormatters:[FilteringTextInputFormatter.digitsOnly,LengthLimitingTextInputFormatter(6)],
              style:AppTheme.heading.copyWith(letterSpacing:6,fontFeatures:const [FontFeature.tabularFigures()]),
              decoration:InputDecoration(labelText:l10n.authCode),
              validator:(value)=>value==null || value.length!=6?l10n.authCodeRule:null,
              onFieldSubmitted:(_)=>confirm(),
            ))),
            const SizedBox(height:12),
            Text(l10n.authCodeHint,style:AppTheme.secondary),
            const SizedBox(height:AppTheme.gutter),
            AuthError(error),
            const SizedBox(height:8),
            TextButton(onPressed:busy || cooldown>0?null:()=>run(() async{
              await widget.session.resend();
              code.clear();
              if(mounted)setState(()=>resent=true);
            }),child:Text(cooldown>0?l10n.authResendCountdown(cooldown):l10n.authResend)),
            if(resent)Semantics(liveRegion:true,child:Text(l10n.authCodeResent,style:AppTheme.secondary)),
          ]else...[
            if(error!=null)AuthError(error)
            else if(expired)Padding(padding:const EdgeInsets.only(bottom:AppTheme.fieldGap),
              child:Text(l10n.authExpiredCode,style:AppTheme.secondary)),
            if(widget.session.account!=null)
              AuthButton(label:l10n.authSendCode,busy:busy,onPressed:()=>run(() async{
                await widget.session.requestVerification();
                code.clear();
                if(mounted)setState(()=>unusable=false);
              }))
            else
              AuthButton(label:l10n.authRestartRegistration,busy:busy,onPressed:widget.onBack),
          ],
          if(widget.session.account!=null)...[
            const SizedBox(height:AppTheme.fieldGap),
            Align(alignment:Alignment.centerLeft,child:TextButton.icon(
              onPressed:busy?null:()=>run(widget.session.logout),
              icon:const Icon(Icons.logout,size:20),label:Text(l10n.authLogout),
            )),
          ],
        ],
      ),
    );
  }
}
