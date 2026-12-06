import 'package:flutter/material.dart';
import 'package:app/l10n/app_localizations.dart';
import 'api/apiClient.dart';
import 'api/appConfig.dart';
import 'auth/authSession.dart';
import 'auth/sessionStore.dart';
import 'clubs/invitationLinks.dart';
import 'pages/auth/authGate.dart';
import 'theme/appTheme.dart';

void main(){
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MainApp());
}

class MainApp extends StatefulWidget{
  const MainApp({super.key});
  @override
  State<MainApp> createState()=>_MainAppState();
}

class _MainAppState extends State<MainApp>{
  AuthSession? session;
  InvitationLinks? invitations;

  @override
  void initState(){
    super.initState();
    try{
      final url=AppConfig.apiUrl;
      invitations=InvitationLinks(url,AppConfig.invitationUrl)..start();
      session=AuthSession(ApiClient(url),SessionStore(url));
      session!.restore();
    }on FormatException{
      // A missing/invalid release configuration must not choose a server silently.
    }
  }

  @override
  void dispose(){invitations?.dispose();session?.dispose();super.dispose();}

  @override
  Widget build(BuildContext context)=>MaterialApp(
    debugShowCheckedModeBanner:false,
    onGenerateTitle:(context)=>AppLocalizations.of(context)!.appTitle,
    themeMode:ThemeMode.dark,darkTheme:AppTheme.dark,
    localizationsDelegates:AppLocalizations.localizationsDelegates,
    supportedLocales:AppLocalizations.supportedLocales,
    home:session!=null?AuthGate(session:session!,invitations:invitations):const _ConfigurationError(),
  );
}

class _ConfigurationError extends StatelessWidget{
  const _ConfigurationError();
  @override
  Widget build(BuildContext context)=>Scaffold(body:SafeArea(child:Center(
    child:Padding(padding:const EdgeInsets.all(AppTheme.gutter),child:Text(
      AppLocalizations.of(context)!.authConfigurationError,
      style:AppTheme.body,textAlign:TextAlign.center,
    )),
  )));
}
