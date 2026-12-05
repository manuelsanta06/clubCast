// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../api/apiClient.dart';
import '../../auth/authSession.dart';
import '../../theme/appTheme.dart';
import 'authWidgets.dart';

class LoginPage extends StatefulWidget{
  const LoginPage({super.key,required this.session,required this.onRegister});
  final AuthSession session;
  final VoidCallback onRegister;
  @override
  State<LoginPage> createState()=>_LoginPageState();
}

class _LoginPageState extends State<LoginPage>{
  final form=GlobalKey<FormState>();
  final email=TextEditingController();
  final password=TextEditingController();
  bool busy=false;
  ApiFailure? error;

  Future<void> submit() async{
    if(busy || !form.currentState!.validate())return;
    FocusScope.of(context).unfocus();
    setState((){busy=true;error=null;});
    try{
      await widget.session.login(email.text,password.text);
      TextInput.finishAutofillContext();
      password.clear();
    }on ApiFailure catch(failure){
      if(mounted)setState(()=>error=failure);
    }finally{
      if(mounted)setState(()=>busy=false);
    }
  }

  @override
  void dispose(){email.dispose();password.dispose();super.dispose();}

  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    return AuthLayout(title:l10n.authLoginTitle,description:l10n.authLoginDescription,
      brand:true,busy:busy,child:AutofillGroup(child:Form(key:form,child:Column(
        crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          TextFormField(
            onTapOutside:(_)=>FocusManager.instance.primaryFocus?.unfocus(),
            controller:email,enabled:!busy,keyboardType:TextInputType.emailAddress,
            textInputAction:TextInputAction.next,autofillHints:const [AutofillHints.username],
            autocorrect:false,enableSuggestions:false,
            decoration:InputDecoration(labelText:l10n.authEmail),
            validator:(value)=>value==null || value.trim().isEmpty?l10n.authRequired:null,
          ),
          const SizedBox(height:AppTheme.fieldGap),
          PasswordField(controller:password,enabled:!busy,onSubmit:submit,
            validator:(value)=>value==null || value.isEmpty?l10n.authRequired:null),
          const SizedBox(height:AppTheme.gutter),
          AuthError(error),
          AuthButton(label:l10n.authLogin,busy:busy,onPressed:submit),
          const SizedBox(height:AppTheme.fieldGap),
          TextButton(onPressed:busy?null:widget.onRegister,child:Text(l10n.authCreateAccount)),
        ],
      ))),
    );
  }
}
