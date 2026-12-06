// ignore_for_file: file_names
import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import '../../auth/authSession.dart';
import '../../theme/appTheme.dart';
import '../clubs/clubWorkspace.dart';
import 'authWidgets.dart';
import 'loginPage.dart';
import 'registerPage.dart';
import 'verificationPage.dart';

class AuthGate extends StatefulWidget{
  const AuthGate({super.key,required this.session});
  final AuthSession session;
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
  Widget build(BuildContext context)=>ListenableBuilder(listenable:widget.session,
    builder:(context,_){
      final session=widget.session;
      if(session.account!=null)registering=false;
      final pages=<Page<void>>[
        if(session.state!=SessionState.ready)
          MaterialPage(key:const ValueKey('session'),name:'/session',
            child:_SessionPage(session:session))
        else if(session.account?.emailVerified==true)
          MaterialPage(key:ValueKey('clubs-${session.account!.id}'),name:'/clubs',
            child:ClubWorkspace(session:session,account:session.account!))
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
      return NavigatorPopHandler<Object?>(
        enabled:session.account?.emailVerified!=true,
        onPopWithResult:(_)=>navigator.currentState!.maybePop(),
        child:Navigator(key:navigator,pages:pages,onDidRemovePage:(page){
          if(page.key==const ValueKey('verify') && session.account==null && session.challenge!=null){
            session.abandonVerification();
          }
          if(page.key==const ValueKey('register') && registering && session.account==null){
            setState(()=>registering=false);
          }
        }),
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
