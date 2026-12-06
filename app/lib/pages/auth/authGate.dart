// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../auth/authSession.dart';
import '../../clubs/invitationLinks.dart';
import '../../clubs/clubsApi.dart';
import '../clubs/acceptInvitationPage.dart';
import '../../theme/appTheme.dart';
import '../clubs/clubWorkspace.dart';
import 'authWidgets.dart';
import 'loginPage.dart';
import 'registerPage.dart';
import 'verificationPage.dart';

class AuthGate extends StatefulWidget{
  const AuthGate({super.key,required this.session,this.invitations});
  final AuthSession session;
  final InvitationLinks? invitations;
  @override
  State<AuthGate> createState()=>_AuthGateState();
}

class _AuthGateState extends State<AuthGate>{
  final navigator=GlobalKey<NavigatorState>();
  bool registering=false;

  void back(){
    if(widget.session.challenge!=null){widget.session.abandonVerification();}
    else{setState(()=>registering=false);}
  }

  @override
  Widget build(BuildContext context)=>ListenableBuilder(listenable:Listenable.merge([widget.session,widget.invitations]),
    builder:(context,_){
      final session=widget.session;
      if(session.account!=null)registering=false;
      final pages=<Page<void>>[
        if(session.state!=SessionState.ready)
          MaterialPage(key:const ValueKey('session'),name:'/session',
            child:_SessionPage(session:session))
        else if(session.account?.emailVerified==true)
          MaterialPage(key:ValueKey('clubs-${session.account!.id}'),name:'/clubs',
            child:ClubWorkspace(session:session,account:session.account!,invitations:widget.invitations))
        else if(session.account!=null)
          MaterialPage(key:const ValueKey('pending'),name:'/verify',
            child:VerificationPage(session:session))
        else...[
          MaterialPage(key:const ValueKey('login'),name:'/login',child:LoginPage(
            session:session,onRegister:()=>setState(()=>registering=true))),
          if(registering)
            MaterialPage(key:const ValueKey('register'),name:'/register',
              child:RegisterPage(session:session,onBack:back)),
          if(session.challenge!=null)
            MaterialPage(key:const ValueKey('verify'),name:'/verify',
              child:VerificationPage(session:session,onBack:back)),
        ],
      ];
      final pending=widget.invitations?.token;
      final invitationKey=ValueKey('invitation-${session.account?.id}-${widget.invitations?.generation}');
      if(session.state==SessionState.ready && session.account?.emailVerified==true && pending!=null){
        pages.add(MaterialPage(key:invitationKey,name:'/invitation',
          child:AcceptInvitationPage(api:ClubsApi(session),links:widget.invitations!,token:pending)));
      }
      return NavigatorPopHandler<Object?>(
        onPopWithResult:(_)=>navigator.currentState!.maybePop(),
        child:Column(children:[
          if(pending!=null && session.account?.emailVerified!=true)Material(child:SafeArea(bottom:false,child:Padding(
            padding:const EdgeInsets.symmetric(horizontal:AppTheme.gutter),child:Row(children:[
              Expanded(child:Text(AppLocalizations.of(context)!.invitationSignIn,style:AppTheme.secondary)),
              IconButton(onPressed:()=>widget.invitations?.clear(pending),
                tooltip:AppLocalizations.of(context)!.cancel,icon:const Icon(Icons.close)),
            ]),
          ))),
          Expanded(child:Navigator(key:navigator,pages:pages,onDidRemovePage:(page){
            if(page.key==invitationKey && pending!=null && session.account?.emailVerified==true){
              widget.invitations?.clear(pending);
            }
            if(page.key==const ValueKey('verify') && session.account==null && session.challenge!=null){
              session.abandonVerification();
            }
            if(page.key==const ValueKey('register') && registering && session.account==null){
              setState(()=>registering=false);
            }
          })),
        ]),
      );
    },
  );
}

class _SessionPage extends StatelessWidget{
  const _SessionPage({required this.session});
  final AuthSession session;
  @override
  Widget build(BuildContext context){
    final l10n=AppLocalizations.of(context)!;
    final loading=session.state==SessionState.restoring;
    return Scaffold(body:SafeArea(child:Center(child:SingleChildScrollView(
      padding:const EdgeInsets.all(AppTheme.gutter),child:ConstrainedBox(
        constraints:const BoxConstraints(maxWidth:AppTheme.contentWidth),
        child:Column(mainAxisSize:MainAxisSize.min,children:[
          if(loading)const CircularProgressIndicator(),
          const SizedBox(height:AppTheme.gutter),
          Text(loading?l10n.authRestoring:l10n.authRestoreFailed,
            style:AppTheme.heading,textAlign:TextAlign.center),
          if(!loading)...[
            const SizedBox(height:AppTheme.fieldGap),
            AuthError(session.restoreError),
            AuthButton(label:l10n.retry,busy:false,onPressed:session.restore),
          ],
        ]),
      ),
    ))));
  }
}
