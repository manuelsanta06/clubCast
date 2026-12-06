// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../api/apiClient.dart';
import '../../theme/appTheme.dart';

String authError(AppLocalizations l10n,ApiFailure error)=>switch(error.code){
  'invalid_credentials'=>l10n.authInvalidCredentials,
  'invalid_email'=>l10n.authInvalidEmail,
  'invalid_display_name'=>l10n.authInvalidName,
  'invalid_password'=>l10n.authPasswordRule,
  'verification_invalid'=>l10n.authInvalidCode,
  'verification_expired'=>l10n.authExpiredCode,
  'verification_attempts_exhausted'=>l10n.authExhaustedCode,
  'email_already_verified'=>l10n.authAlreadyVerified,
  'unauthorized'=>l10n.authSessionExpired,
  'rate_limited'=>error.retryAfter!=null?
    l10n.authRateLimitedSeconds(error.retryAfter!):l10n.authRateLimited,
  'network_error'=>l10n.authNetworkError,
  'session_storage'=>l10n.authStorageError,
  'forbidden'=>l10n.clubForbidden,
  'email_not_verified'=>l10n.authVerifyTitle,
  'club_not_found'=>l10n.clubAccessLost,
  'member_not_found'=>l10n.clubAccessLost,
  'invalid_club_name'=>l10n.clubNameRule,
  'last_club_admin'=>l10n.clubLastAdmin,
  'user_not_eligible'=>l10n.clubUserNotEligible,
  'user_not_found'=>l10n.clubAccountsNotFound,
  'choose_admin'=>l10n.clubChooseAdmin,
  'invalid_permissions'=>l10n.clubInvalidPermissions,
  'invalid_invitation_link'=>l10n.invitationInvalidLink,
  'invitation_not_found'=>l10n.invitationNotFound,
  'invitation_used'=>l10n.invitationAlreadyUsed,
  'invitation_expired'=>l10n.invitationExpiredError,
  'invitation_revoked'=>l10n.invitationRevokedError,
  'invitations_unconfigured'=>l10n.invitationUnconfigured,
  'invitation_limit'=>l10n.invitationLimit,
  'club_inactive'=>l10n.invitationClubInactive,
  _=>l10n.authServerError,
};

class AuthError extends StatelessWidget{
  const AuthError(this.error,{super.key});
  final ApiFailure? error;
  @override
  Widget build(BuildContext context)=>error==null?const SizedBox.shrink():
    Padding(padding:const EdgeInsets.only(bottom:AppTheme.fieldGap),child:Semantics(
      liveRegion:true,child:Text(authError(AppLocalizations.of(context)!,error!),
        style:AppTheme.secondary.copyWith(color:AppTheme.danger)),
    ));
}

class AuthButton extends StatelessWidget{
  const AuthButton({super.key,required this.label,required this.busy,required this.onPressed});
  final String label;
  final bool busy;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context)=>SizedBox(width:double.infinity,child:FilledButton(
    onPressed:busy?null:onPressed,
    child:busy?Semantics(label:AppLocalizations.of(context)!.authWorking,
      child:const SizedBox.square(dimension:24,child:CircularProgressIndicator(strokeWidth:2)),
    ):Text(label,textAlign:TextAlign.center),
  ));
}

class AuthLayout extends StatelessWidget{
  const AuthLayout({super.key,required this.title,required this.description,
    required this.child,this.brand=false,this.onBack,this.busy=false,this.footer});
  final String title;
  final String description;
  final Widget child;
  final Widget? footer;
  final bool brand;
  final VoidCallback? onBack;
  final bool busy;

  @override
  Widget build(BuildContext context)=>PopScope(canPop:!busy,child:Scaffold(
    appBar:onBack==null?null:AppBar(leading:BackButton(onPressed:busy?null:onBack)),
    body:SafeArea(child:Column(children:[
      Expanded(child:SingleChildScrollView(
        keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
        padding:const EdgeInsets.all(AppTheme.gutter),
        child:Align(alignment:Alignment.topCenter,child:ConstrainedBox(
          constraints:const BoxConstraints(maxWidth:AppTheme.contentWidth),
          child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            if(brand)...[
              const _Brand(),
              const SizedBox(height:AppTheme.sectionGap),
            ],
            Semantics(header:true,child:Text(title,style:AppTheme.title)),
            const SizedBox(height:12),
            Text(description,style:AppTheme.body.copyWith(color:AppTheme.muted)),
            const SizedBox(height:AppTheme.sectionGap),
            child,
          ]),
        )),
      )),
      if(footer!=null)Padding(padding:const EdgeInsets.all(AppTheme.fieldGap),child:
        Align(alignment:Alignment.center,child:ConstrainedBox(
          constraints:const BoxConstraints(maxWidth:AppTheme.contentWidth),child:footer,
        )),
      ),
    ])),
  ));
}

// Replace this small mark with the final app logo when it is available.
class _Brand extends StatelessWidget{
  const _Brand();
  @override
  Widget build(BuildContext context)=>Row(children:[
    const ExcludeSemantics(child:Icon(Icons.filter_center_focus,size:32,color:AppTheme.accent)),
    const SizedBox(width:12),
    Text(AppLocalizations.of(context)!.appTitle,style:AppTheme.heading),
  ]);
}

class PasswordField extends StatefulWidget{
  const PasswordField({super.key,required this.controller,required this.enabled,
    required this.onSubmit,this.registering=false,this.validator});
  final TextEditingController controller;
  final bool enabled;
  final bool registering;
  final VoidCallback onSubmit;
  final FormFieldValidator<String>? validator;
  @override
  State<PasswordField> createState()=>_PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField>{
  bool hidden=true;
  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    return TextFormField(
      onTapOutside:(_)=>FocusManager.instance.primaryFocus?.unfocus(),
      controller:widget.controller,enabled:widget.enabled,obscureText:hidden,
      autocorrect:false,enableSuggestions:false,
      keyboardType:TextInputType.visiblePassword,textInputAction:TextInputAction.done,
      autofillHints:[widget.registering?AutofillHints.newPassword:AutofillHints.password],
      validator:widget.validator,onFieldSubmitted:(_)=>widget.onSubmit(),
      decoration:InputDecoration(labelText:l10n.authPassword,
        suffixIcon:IconButton(
          onPressed:widget.enabled?()=>setState(()=>hidden=!hidden):null,
          tooltip:hidden?l10n.authShowPassword:l10n.authHidePassword,
          icon:Icon(hidden?Icons.visibility_outlined:Icons.visibility_off_outlined),
        ),
      ),
    );
  }
}
