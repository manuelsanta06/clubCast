// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../api/apiClient.dart';
import '../../auth/authSession.dart';
import '../../theme/appTheme.dart';
import 'authWidgets.dart';

class RegisterPage extends StatefulWidget{
  const RegisterPage({super.key,required this.session,required this.onBack});
  final AuthSession session;
  final VoidCallback onBack;
  @override
  State<RegisterPage> createState()=>_RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage>{
  final form=GlobalKey<FormState>();
  final name=TextEditingController();
  final email=TextEditingController();
  final password=TextEditingController();
  bool busy=false;
  ApiFailure? error;

  Future<void> submit() async{
    if(busy || !form.currentState!.validate())return;
    FocusScope.of(context).unfocus();
    setState((){busy=true;error=null;});
    try{
      await widget.session.register(name.text,email.text,password.text);
      password.clear();
    }on ApiFailure catch(failure){
      if(mounted)setState(()=>error=failure);
    }finally{
      if(mounted)setState(()=>busy=false);
    }
  }

  @override
  void dispose(){name.dispose();email.dispose();password.dispose();super.dispose();}

  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    return AuthLayout(title:l10n.authRegisterTitle,description:l10n.authRegisterDescription,
      onBack:widget.onBack,busy:busy,child:AutofillGroup(child:Form(key:form,child:Column(
        crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          TextFormField(
            onTapOutside:(_)=>FocusManager.instance.primaryFocus?.unfocus(),
            controller:name,enabled:!busy,autofocus:true,autocorrect:false,
            keyboardType:TextInputType.name,textCapitalization:TextCapitalization.words,
            textInputAction:TextInputAction.next,autofillHints:const [AutofillHints.nickname],
            decoration:InputDecoration(labelText:l10n.authDisplayName),
            validator:(value){
              final length=value?.trim().runes.length??0;
              return length<1 || length>100?l10n.authInvalidName:null;
            },
          ),
          const SizedBox(height:AppTheme.fieldGap),
          TextFormField(
            onTapOutside:(_)=>FocusManager.instance.primaryFocus?.unfocus(),
            controller:email,enabled:!busy,keyboardType:TextInputType.emailAddress,
            textInputAction:TextInputAction.next,autofillHints:const [AutofillHints.email],
            autocorrect:false,enableSuggestions:false,
            decoration:InputDecoration(labelText:l10n.authEmail),
            validator:(value)=>value==null || !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
              .hasMatch(value.trim())?l10n.authInvalidEmail:null,
          ),
          const SizedBox(height:AppTheme.fieldGap),
          PasswordField(controller:password,enabled:!busy,onSubmit:submit,registering:true,
            validator:(value){
              final length=value?.runes.length??0;
              return length<15 || length>128?l10n.authPasswordRule:null;
            }),
          const SizedBox(height:8),
          Text(l10n.authPasswordRule,style:AppTheme.secondary),
          const SizedBox(height:AppTheme.gutter),
          AuthError(error),
          AuthButton(label:l10n.authCreateAccount,busy:busy,onPressed:submit),
          const SizedBox(height:12),
          Text(l10n.authCodeDelivery,style:AppTheme.secondary),
        ],
      ))),
    );
  }
}
